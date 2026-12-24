# Lane: phones

See [LANES.md](../LANES.md). What a player gets on a slow phone, three to six times slower than the laptop that was measured in Studio, on a
screen of 800 by 360: in the first level of the campaign, in a fight and in sector 27. And what such a client does less of, by itself.

The lane owns `roblox/client/Slow`, `roblox/client/Detail`, `src/view/Reach` and `tools/frame/device.luau`.

## In short

- A phone three times slower has 55 frames a second in the first level and at the core of sector 27, and some 30 in the fight. One six times slower
  is late everywhere: 25 to 28 in those two, 13 in the fight. In the crowd of sector 27 neither can keep up with the server's clock.
- **What costs is the world's picture**: half of a frame's script. How much is in it matters little, how often it is made does.
- So there is one kind of step, `roblox/client/Slow`: the world is drawn in every third of the game's frames, then in every fourth, where it
  is every other one as ever. All that glides goes on in every frame. It is taken and given back by itself. The crowd at 3 times slower went from
  8.7 to 12.0 frames a second and from 0.34 to 0.58 of the real time, the fight at 6 times slower from 13.3 to 17.5 and from 0.63 to 0.79.
- **Studio agrees**: a laptop in a crowd of 400 units has 26.7 frames a second with the steps and 20.6 without. A step is taken only if the picture's own
  cost says that it saves something, and the second only by a client that is far too late with the first.
- All else that was tried gains less than 3 in 100 of its scene, or nothing that could be measured, and was left out. The table is below.

## A slow phone in Lune

```sh
. tools/env.sh
export SLOW=3 PACE=6 FPS=real FRAME=1 PHONE=800x360        # SLOW=6 for the slowest, 1 for the laptop
export SETTLE=300                                          # ticks before the measure, for Pace and Slow to find their step
MODE=towerDefense sh tools/play/run.sh tools/play/fight.txt                                 # the fight: 120 enemies, 36 turrets
MENU=1 MODE=campaign SECTOR=groundZero sh tools/play/run.sh tools/frame/ground.txt          # the first level, with 12 duos and 16 enemies
MENU=1 MODE=campaign SECTOR=serpulo-27 sh tools/play/run.sh tools/bases/client.txt          # sector 27, at the core
MENU=1 MODE=campaign SECTOR=serpulo-27 sh tools/play/run.sh tools/bases/fight.txt           # sector 27, a hundred units in the view
```

`tools/frame/device.luau` is the phone. With `FPS=real`, each of Roblox's frames is as long as the client's script took by the phone's clock,
and 8 ms for Roblox itself. The game then gets that time, as on a real one. (`MOVED` adds a cost for each part that moves: Studio showed none,
[pace.md](pace.md), slice 2.)

- How fast this machine is, is timed between the frames all through a measure (`meter.yardstick`), since a container's speed changes by half
  from minute to minute. `SLOW=1` gives the fight the script's length that Studio gave on the laptop.
- It says how many frames a second there are, how many of the game's, how late a press is heard and seen, and how much of the time the game's
  clock went: a frame of the game's passes 4 ticks at most, so below 15 of them a second the client's world, and the player's own unit,
  is slower than the server's.
- What Roblox takes on a phone is a guess. Nobody has measured one yet (Studio, below). If it is more, the script's part is less, and so is the
  gain.
- One run is good to 15 in 100. Three in turns are what the tables have.

## What a player gets, and with the steps

On 2026-12-24, on the train `1224-q`. The middle one of three runs each, in turns, and the frames a second of all three. `off` is with `Slow.frame`
doing nothing.

| scene, how slow | | frames a second | of the game's | script of a frame, ms | 99 in 100 within, ms | a press is seen after, ms: mean, longest | the game's clock |
|---|---|---|---|---|---|---|---|
| the first level, 6 | off | 24.8 (21, 25, 32) | 15.2 | 25.2 | 59 | 97, 229 | 0.88 |
| | **on** | 31.8 (31, 32, 34) | 15.3 | 16.8 | 57 | 103, 277 | 0.84 |
| the fight, 3 | off | 32.3 (24, 32, 33) | 16.2 | 16.1 | 57 | 92, 219 | 0.92 |
| | **on** | 30.0 (30, 30, 39) | 16.2 | 17.9 | 49 | 96, 232 | 0.93 |
| the fight, 6 | off | 13.3 (11, 13, 14) | 10.0 | 59.3 | 171 | 163, 362 | 0.63 |
| | **on** | 17.5 (16, 18, 19) | 13.2 | 42.2 | 107 | 114, 289 | 0.79 |
| sector 27, at the core, 6 | off | 28.0 (20, 28, 31) | 14.5 | 20.4 | 62 | 103, 200 | 0.88 |
| | **on** | 29.0 (28, 29, 30) | 16.0 | 18.9 | 62 | 92, 218 | 0.92 |
| sector 27, the crowd, 3 | off | 8.7 (8, 9, 10) | 5.3 | 104.0 | 257 | 289, 599 | 0.34 |
| | **on** | 12.0 (10, 12, 12) | 8.7 | 72.0 | 169 | 179, 360 | 0.58 |
| sector 27, the crowd, 6 | off | 6.0 (5, 6, 7) | 3.3 | 164 | 310 | 466, 764 | 0.22 |
| | **on** | 5.3 (5, 5, 6) | 3.3 | 180 | 374 | 426, 743 | 0.24 |

- **It gains where a client is far too late.** The fight at 3 and the core at 6 are close to 28 frames a second, where the step begins: nothing
  that can be told from chance there. The first level at 6 has more frames, and its clock and presses are as they were.
- The crowd at 6 gains nothing that can be told from chance either.
- The first level and the core at 3 have 55 frames a second, on and off, and take no step. One run each.
- The laptop (`SLOW=1`) has 59 in the fight and takes no step. In the crowd it has 31 here and was at step 1. Studio had 58 to 59 in sector 27's
  crowd on that laptop, where it takes none: this model is too hard on that scene.
- Before the train had `Pace.LIMIT` at 65 ms the same steps gained more: the fight at 3 went from 22.2 to 33.8, the first level at 6 from 19.7 to 30.3,
  the core at 6 from 15.5 to 26.5.
- **These are with #594 as it was.** Since then the second step is for the latest only, and a step has to save something (below). Runs of that, on `train/1224-t` and
  not in turns with ones without: the fight at 6 had 20.3 and 18.2 frames a second, for 15.7 and 15.3 without on `train/1224-s`. The first level at 6 had 27.7 and 27.3, at
  step 1: some 4 fewer than with both steps, and its picture is drawn in every third frame and not every fourth. The crowd at 3 had 10.0 and 9.7, for 10.3 and
  9.3 without: there it is the clock that gains, 0.49 and 0.44 for 0.44 and 0.40.

## In Studio

The coordinator's, 2026-12-24, with #594 as it was then: 400 units, 911 by 416, a warm laptop, 24 turns within one run.

| | frames a second | script, ms | render thread, ms | 95 in 100 within, ms |
|---|---|---|---|---|
| with the steps | 26.7 | 16.2 | 19.3 | 54.7 |
| `STEPS = { 0, 0 }` | 20.6 | 25.7 | 20.7 | 69.7 |

It went to step 2 in its first forty frames and stayed: two changes in 2,900 frames. A fight of 121 units has about 50 frames and takes no step.

**Does it help when half of a frame is the render thread? Yes, by the script.** The render thread had 1.4 ms less, the script 9.5. So what a step gains goes
by what the script's part of the picture is, whatever Roblox has beside it. That is what the rule asks for (below).

**Would the first step do there?** It has most of it. `tools/crowds/wave.txt` with `WINDOW=911x416 VSYNC=0 SLOW=1.4 ROBLOX=18` comes near to those numbers. Held
at a step, three runs each, the middle one:

| the world is drawn | frames a second | script, ms | 99 in 100 within, ms |
|---|---|---|---|
| as ever | 24.0 (23.2, 24.0, 27.7) | 23.6 | 56 |
| every 9 ticks | 28.3 (28.2, 28.3, 28.7) | 17.4 | 54 |
| every 13 | 29.2 (28.8, 29.2, 29.5) | 16.4 | 47 |

So the second is now taken below 20 frames a second only, and given back above 25. In that scene the client settles at step 1, with 28.2, 29.5, 30.2 and 28.7 frames.
Studio hasn't tried that yet.

## The steps (`roblox/client/Slow`)

Gained: held at that step, against step 0, three runs each before `Pace.LIMIT` changed.

| step | the world is drawn | taken away | gained |
|---|---|---|---|
| 0 | in every other of the game's frames, about 8 times a second on a late client | nothing | |
| 1 | every 9 ticks: in every third | effects, turning turrets and walking legs change 5 to 6 times a second. What appears, as a bullet or a unit, is seen up to 70 ms later | the fight at 3: 19.5 to 25.8 frames a second. The first level at 6: 25.3 to 28.0 |
| 2 | every 13 ticks: in every fourth | the same 4 times a second, up to 130 ms later | the fight at 3: 19.5 to 28.5. The first level at 6: 25.3 to 30.3 |

- **When**: every second it looks at Roblox's frames in that time. Fewer than 28 a second is late, and with the first step fewer than 20. The game has to have at
  least 35 in 100 of the time (`Pace.typical / Pace.apart`), and all steps together have to save at least 4.
- **What a step saves** is known without trying it: a frame of the game's that draws the world costs so much more than one that doesn't. Every second one draws
  it, and with both steps every fourth. So they save a quarter of that difference, for each frame of the game's (`Slow.saves`). By the time from one to the next:

  | scene, how slow | a frame that draws, ms | one that doesn't | saved, in 100 of the time |
  |---|---|---|---|
  | the fight, 3 and 6 | 36, 70 | 22, 47 | 8, 9 |
  | the first level, 6 | 56 | 26 | 15 |
  | sector 27, at the core, 6 | 46 | 27 | 10 |
  | **400 units, and a player who looks away from them**, 3 | 105 | 100 | **1.5** |

  The last one is late and has the game to blame, but not for the picture. #594 as it was would have taken both steps there, for nothing. Frames a second before and
  after a step don't show it: they differ by 15 in 100 from one run to the next, and the fight goes on meanwhile.
- One frame often costs twice as much as the next. So the costs are means of 32 frames, and say nothing before there were 16 of each kind. With means of 8, chance alone
  gave that last client a step 26 times in ten minutes, by a simulation with its costs. With 32 it is about once
  in forty minutes, and in two runs of 22 seconds it took none.
- **Back**: more than 45 a second (more than 25 for the second step), a game that has under 25 in 100 of the time, or a picture that saves under 1.5, for 3 s: one step less.
  A screen that shows no more than 30 frames is what the second of these is for.
- **No flicker**: if a client is late again within 20 s after a step was taken back, the next try comes after twice the time, up to a minute.
  `Slow.spec` has the worst case, a client with 25 frames without a step and 50 with one, for ten minutes.
- **Never**: while the player has a block, plans or an area in hand (`handles`), the world is drawn as often as ever. A press is drawn at once,
  at any step (`Turns.pressed`). The camera, the player's unit, other units and bullets glide in every frame (`Stage.between`).
- The margin that is drawn around the view grows with the wait, up to a quarter of the view's height, or a camera that moves would call for a
  new picture before its time. Without that the step to 9 ticks saved next to nothing in the fight, whose player walks.
- `Turns.draws` is right in the frame that draws, whether that is the third or the fourth: else a bullet that hit would still fly in the picture.

`Detail` (dust, smoke and casings) and `Throngs` (few effects of a kind at one place) stay as they were.

## Tried and left out

In turns within one run, each against the same scene without it, script of a whole frame:

| less of | the fight | sector 27's crowd | why |
|---|---|---|---|
| **the world drawn every 9 ticks** | -13 in 100 | -6 | kept: step 1 |
| **every 13 ticks** | -17 | -25 | kept: step 2 |
| a unit's look renewed in every second drawing only | -7 | 0 | with the steps it is 4, and legs and weapons stand for half a second |
| `Throngs` at a half and at a quarter of its counts | 0, +5 in 100 | not run, +2 | what costs isn't the number of effects |
| the interface ten times a second | -1 | -10 on an older tree, not certain | it stands still most of the time already (`Panes`) |
| sprites under 3 pixels | | | they are 2 to 4 in 100 of all commands on that screen |
| soft shadows, outlines | | | 8 in 100 of a crowd's commands, no time that could be measured there (crowds.md) |
| floor decoration | | | it is in the baked floor and costs nothing in a frame |
| how far the world is loaded | | | a client has it all from the start, and what is far has its own lanes (horizon, clientunits) |

- A shake of the camera under light had the world drawn in every frame, 59 ms against 41 in the crowd. The lane pace mended that by itself.
- The long frames of the first level, 70 to 140 ms, were this tool's decoding of pictures, which is Roblox's work. They are out of the measure.

## What a player could notice

- Effects, turrets that turn, walking legs, the turn of one's own weapons and rain change in 4 to 6 steps a second in place of 8, on a client that is
  late. Places go on in every frame: a unit's drawn place was followed tick by tick over three drawings, and none jumped.
- A bullet, a building or a unit that comes appears a little later, and what went stays as long.

## What is left

- **The slowest phone in the crowd of sector 27** is out of reach of any step: 5 to 6 frames a second, and its clock goes at a quarter of the server's. The game itself (`Logic`, the targets of 100
  units and as many turrets) is most of it there. Lanes targets, clientunits and bullets2 have that.
- Studio with a real phone, or its emulator with a slow processor, would say what Roblox itself takes there. The steps ask only for what the client
  measures by itself, so they need no change for it.
- In a scene near 15 of the game's frames a second a step gives frames, and the game's clock may lose a little for it: from 0.92 to 0.82 in the middle of three runs
  with 400 units (`tools/crowds/client.txt`), but 0.91 both times in `wave.txt`. The frame that draws is as long as before, and `Pace` goes by the average of five. Not settled.
- In Studio, if someone looks again: the crowd of 400 units should settle at step 1, with nearly the frames that it had at step 2.
