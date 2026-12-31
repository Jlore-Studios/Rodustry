# Lane: snappy

How long the game takes to answer a press, and every fixed wait a player meets. What a frame costs is in the other lanes' notes; the time until a
world stands is in [arrive.md](arrive.md).

The aims: something changes on the screen in the next frame, a dialog can be used within 0.1 s and is whole within 0.15 s, and nobody waits a
fixed time that hides nothing.

`tests/roblox/Answers.spec` holds the numbers marked with *. It is the whole client in Lune, 60 frames a second, over the menu, and counts frames. So
it says what the game does with a frame, and not how long Roblox takes for one.

## From a press

In frames of 1/60 s after the one that heard it.

| | Before | Now |
|---|---|---|
| A button looks pressed* | 1 | 1 |
| A dialog begins to show, once the button is let go*: settings, database, about, join, custom games, load, schematics, research, language | 2 | 1 |
| It is whole* | 7 (0.117 s) | 6 (0.1 s) |
| It begins to go* | 1 | 1 |
| It is gone* | 6 | 6 |
| The loading screen covers all* | 1 | 1 |
| The loading screen is gone, once the world can be played in* | 30 (0.5 s) | 9 (0.15 s) |

- **The empty first frame** (`ui.quick`, a host's switch): upstream's action for a dialog is "clear, then fade in", one after the other, and an action that
  ends takes the rest of its frame. So the first frame of each dialog had nothing in it. Now both begin at once. The fade is upstream's 0.1 s as before, and
  without the switch all of it is.
  What it costs: the first frame has the dialog laid out and drawn, which were two. The longest frame of an opening, ms in Lune, the least of 7 openings, three rounds in turns, before and now:
  settings 9.1 9.1 9.3 and 10.7 9.7 11.7, database 23.3 21.2 25.1 and 24.9 25.6 26.4, about 38.3 36.4 51.4 and 36.5 40.1 50.4. Objects changed in it: 143 and 161, 312 and 289, 691 and 689.
- **The loading screen** (`LoadingFragment.fades`): upstream's 0.5 s are over a world in which the player already is and which already runs. The demo's
  client has 0.15 (`Launcher`'s `CLEARS`).

In a crowded fight one of the game's frames takes several of Roblox's (`Pace`), and a press waits for the one that is under way and for its own. `Pace` with a clock of the test's,
3 ms of interface in each of the game's frames, 300 presses: Roblox's frames until a press shows, the mean and the most.

| The game's own part of its frame | Before | Now |
|---|---|---|
| 4 ms | 2.2 (3) | 1.5 (2) |
| 10 ms | 3.5 (5) | 1.7 (3) |
| 20 ms | 5.5 (8) | 2.4 (5) |
| 30 ms | 4.4 (7) | 1.9 (4) |

- **The interface goes first in the frame that hears a press** (`Launcher`'s `answers`): it was the fourth of the game's parts, after its rules, the controls and the world. It has one turn in the frame as before, and the
  others go in their order. Only for a finger or a button of the mouse, down or up: a key is as often the game's own. `Answers.spec` holds the order, `Pace.spec` what it saves.

## Fixed waits

In seconds. "Upstream" is upstream's own number, and stays.

| Where | How long | Whose | What it is for |
|---|---|---|---|
| A dialog fades in, and out | 0.1 | upstream | |
| A dialog whose frame was long fades on | by 1/25 a frame at most (`Panes.FADES`) | ours | without it the dialog jumps in |
| `ui.loadAnd` (a map or a save is loaded, a server is hosted) | 7 ticks | upstream | the loading screen must be on the screen before the frame that loads |
| A server is joined | 2 ticks | upstream | the same |
| A launch: until the core flies | 5, 8 or 9 ticks | upstream | the same |
| A launch: the core flies off, and lands | 2.7 each (the core's `landDuration`, 160 ticks) | upstream | hides the world that is loaded meanwhile (`Place.ahead` asks for it as the launch begins) |
| The menu's second column | 0.15 in, 0.2 out | upstream | it is under the pointer from the first frame |
| Panels of the HUD (blocks, players, minimap) | 0.06 to 0.07 | upstream | |
| Game over's numbers | 0.3 each, 0.05 after one another | upstream | a player can press from the first frame on |
| A toast of the HUD | 1 in, 2.5, 1 out | upstream | covers nothing that can be pressed |
| The menu's battle fades in | 0.35, after 60 frames (`Backdrop.FADES`) | ours | hides its first frames; the menu can be pressed all the while |
| Pictures a second while it loads | 10 (`LOADING_FPS`) | ours | the rest of the time loads |
| A list that is scrolled by the wheel glides after | 0.4 for one step of the wheel, from the next frame on | upstream | a finger or the bar has the list at once |

## From one place to another

- **A world**: 6.2 to 6.8 s in Studio from the place's start until it stands (the notes of arrive). The world is asked for before the content has loaded, the content before the
  interface. The pictures of maps, the planets' meshes and the list of effects follow later.
- **To the next sector**: the server makes the next world while the core flies.
- **What a place around this one can do**: ask for its next place before its own scenes are over, and set `ui.quick` and `loadfrag.fades` as the demo's `Launcher` does.

## In Studio

1. The demo's place, the menu. Press Settings, then Escape, ten times in a row. It is there as the button comes up, and there is no moment in which nothing happens.
2. Custom game, any map, Play. As soon as the loading screen begins to go it is gone: you no longer see the world through grey for half a second.
3. With a stopwatch, in the command bar on the client, while a dialog is opened: it prints how many frames there are between the release and the first change on the screen.

```lua
local gui, input, run = game.Players.LocalPlayer.PlayerGui, game:GetService("UserInputService"), game:GetService("RunService")
input.InputEnded:Connect(function(what)
	if what.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
	local began, frames, seen = os.clock(), 0, false
	local heard = gui.DescendantAdded:Connect(function() seen = true end)
	while not seen and frames < 60 do run.RenderStepped:Wait() frames += 1 end
	heard:Disconnect()
	print(frames, "frames,", math.round((os.clock() - began) * 1000), "ms")
end)
```
