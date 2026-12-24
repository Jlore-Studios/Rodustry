# Lane: phones

See [LANES.md](../LANES.md). What a player gets on a slow phone, three to six times slower than the laptop that was measured in Studio, on a
screen of 800 by 360: in the first level of the campaign, in a fight and in sector 27. And what such a client does less of, by itself.

The lane owns `roblox/client/Slow`, `roblox/client/Detail`, `src/view/Reach` and `tools/frame/device.luau`.

## In short

- A phone three times slower is short of time in a fight only. One six times slower is everywhere.
- **What costs is the world's picture**: half of a frame's script. How much is in it matters little, how often it is made does.
- So there is one kind of step, `roblox/client/Slow`: the world is drawn in every third of the game's frames, then in every fourth, where it
  is every other one as ever. All that glides goes on in every frame. @SHORT@
- All else that was tried gains less than 3 in 100 of its scene, or nothing that could be measured, and was left out. The table is below.

## A slow phone in Lune

```sh
. tools/env.sh
export SLOW=3 PACE=6 FPS=real FRAME=1 PHONE=800x360        # SLOW=6 for the slowest, 1 for the laptop
MODE=towerDefense sh tools/play/run.sh tools/play/fight.txt                                 # the fight: 120 enemies, 36 turrets
MENU=1 MODE=campaign SECTOR=groundZero sh tools/play/run.sh tools/frame/ground.txt          # the first level, with 12 duos and 16 enemies
MENU=1 MODE=campaign SECTOR=serpulo-27 sh tools/play/run.sh tools/bases/client.txt          # sector 27, at the core
MENU=1 MODE=campaign SECTOR=serpulo-27 sh tools/play/run.sh tools/bases/fight.txt           # sector 27, a hundred units in the view
```

`tools/frame/device.luau` is the phone. With `FPS=real`, each of Roblox's frames is as long as the client's script took by the phone's clock,
and what Roblox itself takes: 8 ms and 2.7 µs times `SLOW` for each part that moved. The game then gets that time, as on a real one.

- How fast this machine is, is timed between the frames all through a measure (`meter.yardstick`), since a container's speed changes by half
  from minute to minute. `SLOW=1` gives the fight the script's length that Studio gave on the laptop.
- It says how many frames a second there are, how many of the game's, how late a press is heard and seen, and how much of the time the game's
  clock went: a frame of the game's passes 4 ticks at most, so below 15 of them a second the client's world, and the player's own unit,
  is slower than the server's.
- What Roblox takes on a phone is a guess. Nobody has measured one yet (Studio, below). If it is more, the script's part is less, and so is the
  gain.
- One run is good to 15 in 100. Three in turns are what the tables have.

## What a player gets, and with the steps

The middle one of three runs each, in turns, on 2026-12-24. `off` is with `Slow.frame` doing nothing.

@TABLE@

## The steps (`roblox/client/Slow`)

| step | the world is drawn | taken away | gained |
|---|---|---|---|
| 0 | in every other of the game's frames, about 8 times a second on a late client | nothing | |
| 1 | every 9 ticks: in every third | effects, turning turrets and walking legs change 5 to 6 times a second. What appears, as a bullet or a unit, is seen up to 70 ms later | @S1@ |
| 2 | every 13 ticks: in every fourth | the same 4 times a second, up to 130 ms later | @S2@ |

- **When**: every 1.5 s it looks at the frames of Roblox's in that time. Fewer than 28 a second, of which the game has at least 35 in 100 of the
  time (`Pace.typical / Pace.apart`): one step more. The game's part is asked for because drawing less helps nobody whose time goes elsewhere.
- **Back**: more than 45 a second, or a game that has under 25 in 100, for 3 s: one step less. The gap between 28 and 45 is wider than what the
  steps gain, so a step doesn't undo its own reason. The second condition is for a screen that shows no more than 30 frames.
- **No flicker**: if a client is late again within 20 s after a step was taken back, the next try comes after twice the time, up to a minute.
  `Slow.spec` has the worst case, a client with 25 frames without a step and 50 with one, for ten minutes.
- **Never**: while the player has a block, plans or an area in hand (`handles`), the world is drawn as often as ever. A press is drawn at once,
  at any step (`Turns.pressed`). The camera, the player's unit, other units and bullets glide in every frame (`Stage.between`).
- The margin that is drawn around the view grows with the wait, up to a quarter of the view's height, or a camera that moves would call for a
  new picture before its time. Without that a player who walked had nothing of the steps.
- `Turns.draws` is right in the frame that draws, whether that is the third or the fourth: else a bullet that hit would still fly in the picture.

`Detail` (dust, smoke and casings) and `Throngs` (few effects of a kind at one place) stay as they were.

## Tried and left out

In turns within one run, each against the same scene without it, script of a whole frame:

| less of | the fight | sector 27's crowd | why it is out |
|---|---|---|---|
| **the world drawn every 9 ticks** | -13 in 100 | -6 | kept: step 1 |
| **every 13 ticks** | -17 | -25 | kept: step 2 |
| a unit's look renewed in every second drawing only | -7 | 0 | with the steps it is 4, and legs and weapons stand for half a second |
| `Throngs` at a half and at a quarter of its counts | 0, +5 | 0, +2 | what costs isn't the number of effects |
| the interface ten times a second | -1 | -10 in one run, 0 in others | it stands still most of the time already (`Panes`) |
| sprites under 3 pixels | | | they are 2 to 4 in 100 of all commands on that screen |
| soft shadows, outlines | | | 8 in 100 of a crowd's commands, no time that could be measured (crowds.md) |
| floor decoration | | | it is in the baked floor and costs nothing in a frame |
| how far the world is loaded | | | a client has it all from the start, and what is far has its own lanes (horizon, clientunits) |

- A shake of the camera under light had the world drawn in every frame, 59 ms against 41 in the crowd. The lane pace mended that by itself.
- The long frames of the first level, 70 to 140 ms, were this tool's decoding of pictures, which is Roblox's work. They are out of the measure.

## What is left

- **The slowest phone in the crowd of sector 27** is out of reach of any step: @CROWD@. The game itself (`Logic`, the targets of 100
  units and as many turrets) is most of it there. Lanes targets, clientunits and bullets2 have that.
- Studio with a real phone, or its emulator with a slow processor, would say what Roblox itself takes there. The steps ask only for what the client
  measures by itself, so they need no change for it.
