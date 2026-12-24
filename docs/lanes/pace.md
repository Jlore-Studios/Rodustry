# Lane: pace

When the work of a frame is done. The lane owns `roblox/client/Pace`, `Breaks`, `Turns`, `Stage`, `Screen.turn` and
`host/HostApplication`, `src/view/Glides`, and the measure of how even the frames are (`tools/frame/evenness.luau`).

The aim is 60 frames a second for a player: our script at most 6 ms a frame on average, and 9 in 99 of 100 frames, in a fight
(`tools/play/fight.txt`) and in the largest base (`tools/bases/client.sh`).

## The design

A frame of the game (input, `Logic`, `Control`, `Renderer`, `UI`, the packets) is 15 to 35 ms of script. Until now one of Roblox's
frames ran one of the game's from its beginning to its end, so the screen stood for as long. Now the two are independent.

**In each of Roblox's frames** `HostApplication.step` runs `Pace.step`, which does two things:

1. It goes on with the game's frame for `Pace.BUDGET`, 6 ms. That runs in a coroutine of its own and waits only where it says so
   (`Breaks.slice`, or `Threads.slice` in `src/`). If it ends with time to spare, the next one begins at once, if time went by since it
   began. So a small world still has one whole frame of the game in each of Roblox's.
2. `Stage.between` moves what glides: the camera, the player's unit, the other units and the bullets. That is 1 to 2 ms.

**What is under way is the game's alone.** Between two slices nothing reads or changes the game's state: `Stage.between` works on
copies of the places (`Glides`), and on the sprites that are already on the screen. So it doesn't matter where a slice ends, as long
as no code around that place holds something half done.

**What a slice has made is shown all at once.** The renderer draws into a list, which nobody sees. `WorldView.show` then shows it in one
piece, and so does the interface. Neither has a place to wait inside.

### Where a frame may wait

| Place | What is around it |
|---|---|
| `Launcher`'s and `HostApplication`'s listeners | between two modules: `Logic`, `Control`, `Renderer`, `UI`, `NetServer`, `NetClient` |
| `FarUnits.update`, `Turrets.update` | before each unit and each building, in a server's game. `EntityGroup.update` allows entities to come and go there anyway |
| `DrawList.sees`, which the entry script sets | before each entity that draws |
| `Renderer.draw` | before the blocks draw, and before the list is sorted |
| `BlockRenderer.drawBlocks` | before each 16th block and each 16th light (lane `spikes`) |
| `Stage.game` | before the list is finished, as its lights are worked out (`WorldView.ready`, lane `spikes`), and before it is shown |
| `TaskQueue.run` | before each function that was posted, so between two packets (lane `spikes`) |
| `UI.update`, `Screen.frame` | between act and draw, before the list is finished, and before it is shown |

`Breaks.slice("the world")` names a piece that is long. What it took of late is remembered, and it waits for the next slice if this one
has no room for it. Without that, 5 ms of showing began at the end of a slice, and the frame was 11 ms.

`Breaks.rest` stays for work that takes seconds (loading): it may leave the screen half made, and it waits for as long as Roblox likes.
A frame that waits there, or for an answer of the server's, goes on by itself, and `Pace` lets it. The screen goes on meanwhile.

### The clock, and slow devices

- The game's frame is given the real time since its last one began. Its clock can't pass more than 4 ticks in one
  (`Vars.maxDeltaClient`). What a late frame has over that is the next one's, so that nothing runs slower.
- **No client falls behind for ever.** Each of the game's frames has to end within `most` of Roblox's: the budget grows to what the last
  two cost, shared out, and the last slice has no end. `most` is 3 at first. If the game's frames then are more than `Pace.LIMIT`, 65 ms,
  apart on average, it is one less, until each is whole, as before this lane. After 0.5 to 4 seconds it tries at least three again.
- That is learned by trying and not worked out from the lengths of the frames. The first version did work it out, and stayed at
  whole frames for good: a whole frame makes Roblox's long, and long ones left no time for slices. The second one tried again only after a
  time, up to 4 seconds. After a slow second, as when a large world has just loaded, a client stayed at 32 frames a second though it had
  room for 60. So it also tries at once when the game's frames cost a fifth less than when it gave up. A screen shows a picture every 60th of
  a second or misses it, so two slices can be worse than one where three are fine.
- `Detail` (fewer small effects on a slow client) and the frames a second that a player can have shown go by Roblox's frames.

### What glides

`src/view/Glides.luau` has the places. When a frame of the game begins, the time and the places of everything are noted (`aim`).

- **What others move, and the bullets, are shown a little late**: they go to the game's last places at the speed that they had, and arrive
  as the next ones come. How late is learned: as little as the longest wait of the last 30 frames of the game allows, and 8 ms more. It
  is made up for at a twentieth of the speed, so nobody sees it. If the game's next frame is late all the same, things stand
  for a moment, and never go further than the game had them.
- **The player's own unit isn't late.** It goes on as it went (`Ahead`), and if the game has it elsewhere, what is shown is there within
  a few frames, without a jump.
- **The camera** glides as the others do. If it follows the player's unit, only its distance from that is late. Otherwise the unit would
  shiver on the screen.
- What is further off than 48 units was put there, and is there at once. A camera that went further than it sees, too.
- If the game's frame is done in Roblox's own, all is shown just where the game has it, to the bit.

A new picture has everything where it is shown now, not where the game drew it (`Glides.adopt`, `DrawList.shift`), so nothing jumps back.

### Input

An event comes between two frames and is heard at the beginning of the game's next one, in its order, once. By then the camera on the
screen may be elsewhere than the game's. So each event notes what the player saw (`Stage.sees`) and is run with the game's camera put
there (`Stage.through`): a click means what was under it. What the event itself moves of the camera stays.

### What was thought through

- **Snapshots and packets** were posted to the end of a frame of the game before, and still are. None comes in the middle.
- **A world that ends or changes** does so in the game's frame, so never between two slices of its own. A menu clears the glides.
- **A fault** in a slice is caught by the same code as before (`guarded`): it is told once, the frame ends, the next one begins, even if what
  puts things right after it fails too. A fault
  in `between` is told the same way and doesn't end the frame.
- **`Pace.BUDGET` changed while a frame is under way**: that frame is finished, and the next one goes by the new one.
- **A window without focus**: Roblox runs no or few frames then. One that is longer than 0.13 seconds is given to the game whole.
- **Light and weather**: the light lane has them reach as far as the camera's margin (`lane/light-01-pictures`), so that the camera goes on over them.
- **What lies behind a world** (`edged` in Stage: a texture, a planet, a callback) goes with the camera, or slower than the world. So there the
  camera still moves only when the world is drawn.
- **A world of one's own, the editor and the menu** have the places between modules and drawn entities, and none in their updates.
- **A place's scripts** that call the client's functions can now run between two slices. Between two units or two buildings, all of them
  are whole, but some have this frame's update and some not yet. `docs/API.md` says to hand packets over between two frames. `Core.app:post`
  is what does that, as `HostNet` has it.

## The numbers

`FPS=real` in `tools/play/client.luau` has each of Roblox's frames last as long as it would: our script, and `ROBLOX=8` ms for Roblox, up to
the next picture of a screen with 60 a second. `SPEED=1.9` says that the player's computer is so many times as fast as this
container, which makes the fight's script what Studio had. The client's own clock is that computer's too. `PACE=6` turns the slices on: `tools/play` has whole frames otherwise, so that its
pictures don't go by the machine's speed.

```sh
sh tools/before.sh            # origin/main in build/before
E="FPS=real SPEED=1.9 FRAME=1 MODE=towerDefense WINDOW=911x416"
env $E FOLDER=build/before/ sh tools/play/run.sh tools/frame/even.txt
env $E PACE=6 sh tools/play/run.sh tools/frame/even.txt
FPS=real SPEED=4.5 PACE=6 sh tools/bases/client.sh        # the largest base's script has Studio's length so
FPS=real SPEED=1.9 PACE=6 sh tools/factories/client.sh
```

### In Studio

On 2026-12-24, the fight at 911x416 on a laptop, in one run, with `Pace.BUDGET` changed between two frames of the game:

| `BUDGET` | frames a second |
|---|---|
| whole (`math.huge`) | 32.4, 32.3 |
| 0.004 | 38.3 |
| 0.006 | 40.9, 35.4 (42 to 47 in another run), 20.5 of the game's |
| 0.009 | 35.8 |

So it stays 6 ms. As a player flew with a key held, the camera's speed differed by 23 and 26 percent from frame to frame, and by 42 and 57
with whole frames. It never stopped, stepped back or jumped.

**It isn't 60 there.** Our script was 9.5 to 11 ms a frame, as what glides and the pieces without a place to wait come on top of the 6.
And Roblox's own work comes after it, not beside it: a frame of 23.3 ms had 12.9 of render CPU and 3.6 of GPU, with 1,698 of 2,289
parts moving and 694 draw calls. The same world standing still ran at 60 with 8.3 ms of render CPU, and Studio without a sprite has 7.2. So
moving 1,700 parts costs 4.6 ms in each of Roblox's frames, beside our script for it. The model below counts 8 ms for Roblox, and so is
too kind by about 5 in a fight: `ROBLOX=13` is nearer.

### Here

Three runs of each in turn, against the train that this slice was joined to (`train/1224-l`). `ROBLOX` is what is counted for Roblox, in ms:

| | `ROBLOX` | frames a second, before | now | script, ms a frame, before | now | 99 in 100 within, before | now |
|---|---|---|---|---|---|---|---|
| fight | 8 | 34.8, 35.3, 35.0 | 57.3, 59.0, 57.5 | 14.5, 13.2, 14.0 | 7.2, 6.8, 7.0 | 28, 32, 39 | 17, 15, 20 |
| flying over it | 8 | 33.5, 35.5, 35.5 | 60.0, 59.5, 60.0 | 12.2, 12.4, 10.9 | 6.4, 6.5, 6.3 | 20, 25, 22 | 9.1, 8.6, 7.7 |
| factories | 8 | 35.7, 34.0, 35.0 | 57.3, 56.0, 58.7 | 11.6, 12.7, 11.7 | 6.5, 6.7, 6.6 | 20, 20, 19 | 11, 11, 10 |
| largest base | 8 | 60, 60, 59 | 60, 60, 60 | 2.8, 3.4, 3.7 | 3.3, 3.3, 3.3 | 8.2, 7.8, 9.5 | 6.6, 6.5, 6.4 |
| fight | 13 | 28.7, 29.5, 28.7 | 29.5, 29.2, 30.0 | 14.0, 11.9, 14.5 | 10.8, 11.9, 10.3 | 37, 24, 64 | 39, 27, 25 |
| flying over it | 13 | 30.0, 30.0, 29.5 | 30.0, 30.5, 29.5 | 11.1, 10.3, 13.2 | 7.5, 8.7, 13.5 | 19, 19, 22 | 14, 17, 22 |

- With 13 ms for Roblox less than 4 are left of a picture, so this model misses every second one with slices or without. Studio, which doesn't
  wait for a picture so strictly, had 32 to 41. The rest has to come from Roblox's own work (Next, 2).
- The largest base is at 60 by what other lanes did (what nobody sees stands still). Slices add nothing there.
- The longest frame of a fight is still 55 to 74 ms (64 to 73 before), about one in a run (Next, 3).
- What it costs: others' units are shown 0.05 to 0.13 seconds late, some 30 px from where the server has them (20 to 27 before), and 0.4 to
  0.8 px off an even way (0.1 to 0.3 before). With whole frames a frame takes 1 to 2 percent longer (`pair.sh`, three runs).

`sh tools/frame/pair.sh` has a clock that stands, so there every frame is whole: it says what the change costs a client without slices.

### Slice 2: fewer parts moved between two pictures. Tried, and left out (#554)

With the tenth batch in Studio the fight had 41 to 44 frames a second, and 54 with `WorldView.glide` doing nothing. So on a slow client half of what
glides had its parts moved in one frame and the other half in the next, never more than 2 pixels from its place (`lane/pace-02-glide`).

- In the model here, which then counted 6 µs for each part moved: 48.6 frames a second became 50.9, 400 parts moved in a frame that glides became
  238, and units were 0.82 px off an even way on average instead of 0.39.
- **In Studio it gained nothing** that can be told from chance: in turns of 2.5 s, 12 rounds, 28.1 frames a second without it, 26.1 with it, and 26.2
  with 3 pixels. A shorter run before had 32.1, 33.1 and 36.9.

So the number of parts that are moved isn't what costs, and nor are draw calls (#550, #555). `MOVED` of `tools/play/client` stays 0. What costs is our
own script: with nothing drawn at all a frame still took 19.2 of 24.5 ms. By part, in Studio on a machine that was busy with other work, ms a frame of 23.5 (7.1 on a quiet one):

| Stage | in it WorldView.show | Renderer (Groups.draw) | glide | Logic | in it updateEntities (units, buildings) | Screen | UI |
|---|---|---|---|---|---|---|---|
| 17.9 | 8.5 | 5.7 (4.2) | 2.0 | 4.9 | 4.5 (2.5, 1.35) | 2.4 | 1.3 |

### Slice 3: the camera over light and weather. The light lane's

It was made here too, without knowing of theirs, and dropped for theirs, which passes the spec of it. What it gave, in the fight in the dark with fog
and rain, flying over it: the camera is 0.35 px off an even way on average, where it was 9 to 11.

### Slice 4: the frame with a new picture

It is the long one, since showing the world is one piece. Could that be spread, or happen less often? `lune run tools/frame/pace` answers such a question in two
seconds: it gives `Pace` a made-up game that costs the same each time, on clients of eight speeds. Runs of the real client vary by a tenth and more. Its costs are
guesses after the fight's (its head), so it says what is better than what, and not how many frames a player has.

Frames a second on a screen with 60 pictures a second and 8 ms of Roblox's own, with a limit of 67 ms:

| speed | 1 | 0.7 | 0.55 | 0.45 |
|---|---|---|---|---|
| as it is | 60 | 33 | 32 | 21 |
| showing the world has places to wait inside | 60 | 33 | 32 | 21 |
| showing it costs half | 60 | 41 | 33 | 25 |
| drawing it costs half | 60 | 45 | 32 | 26 |
| a picture in every third frame of the game's, not every second | 60 | 40 | 32 | 24 |

- **So spreading it gains no frames. Only less work does.** (Without a screen's rate it made the longest frames at speed 0.7 shorter, 13 ms for 17.) The third one is less work too, but such a client has 9 pictures a second already, and would have 6.
- Tried and left out: a picture in every frame of the game's, with fewer of those (26 frames a second for 47, on a slow client with a limit of 80 ms); a last slice that has an end as well; half slices below
  three. A limit above 4 ticks, 67 ms, has the game's clock fall behind for good.
- **What stays:** `Pace.LIMIT` is 65 ms, where it was 60, and the average is of 5 frames, where it was of 4. A slow client gave up slices that its clock had time for.

`tools/frame/pace`, frames a second on such a screen: 26 became 33 at speed 0.7, 24 became 29 at 0.55. The fight in the model of the client, before and now in turns, all at `PACE=6 FPS=real`:

| | frames a second, before | now | 99 in 100 frames of script within, ms, before | now |
|---|---|---|---|---|
| `SPEED=0.9 ROBLOX=8` | 58, 42, 38, 40 | 59, 59, 57, 39 | 11, 23, 26, 25 | 10, 10, 11, 24 |
| `SPEED=0.7 ROBLOX=8` | 31, 28, 29, 32 | 32, 32, 32, 35 | 36, 49, 50, 35 | 34, 41, 48, 23 |
| `SPEED=0.7 ROBLOX=5 VSYNC=0` | 57, 59, 59 | 59, 59, 60 | 23, 19, 20 | 18, 19, 15 |
| `SPEED=0.45 ROBLOX=5 VSYNC=0` | 38, 43, 44 | 38, 38, 51 | 46, 35, 34 | 44, 44, 26 |

The last two rows show no gain in frames a second that can be told from chance. A slow client has some 17 of the game's frames a second for 19, and shows others 5 to 23 ms later on average.

**In Studio** (#575, the fight with 121 units, 911x416, a quiet laptop): in 24 turns within one run 47.1 frames a second with a limit of 0.065 and 46.6 with 0.06, 95 in 100
within 26.1 and 26.5 ms, 99 within 28.8 and 29.6. No difference: `apart` is 0.019 to 0.022 there and never comes near the limit, `most` is 5, and `typical` 0.0036 to 0.0059. So the change is for slower clients only, and only the model says that it helps them.

### Roblox's render thread: it isn't what moves

That frame has 7.1 ms of script and 12.8 of Roblox's render thread (`RenderCPUFrameTime`), with 1,137 primitives and 625 calls. What is known of the 12.8:

- 7.2 to 7.7 are there without any world of ours: Studio's own, and not ours to save.
- In an earlier fight it was 12.9 with 1,700 of 2,289 parts moving, and 8.3 with all of them standing. So nearly all of the world's part came with movement, and little with what stands.
- Yet a third fewer parts that move (#550), or 238 for 400 between two pictures (#554), gave no frames that could be told from chance. Neither trial read `RenderCPUFrameTime`.
- What it isn't, by [objects.md](objects.md) and [sheets.md](sheets.md): draw calls (0.6 ms at most for 500), overlap, shadows and materials, kinds of changes. Nor is it images written as the game runs, which the
  replay of a fight left out: `CHANGES=1` counts none in the fight here.

It could have been that Roblox works by the frame in which anything moves, and not by the part. `tools/frame/render.luau` asked that in Studio (#586), in a crowd of 400 units, 911x416, seven turns of 2 s each:

| what glides between two pictures | frames a second | ms a frame | render thread, ms |
|---|---|---|---|
| all | 25.9 | 38.6 | 18.16 |
| half of them, in turns | 28.1 | 35.6 | 17.91 |
| all, in every second frame | 29.0 | 34.5 | 17.59 |
| nothing | 31.3 | 31.9 | 17.03 |

**So that was wrong.** All gliding is 1.1 ms of the render thread, and what makes the rest of it isn't known. But gliding is 6.7 ms of a frame there, and some 5.5 of them are on the script's side: ours, and what Roblox does at once with parts that got a new place.

### What gliding costs on the script's side

Of those 5.5 ms little is ours to save, so nothing was changed:

- **Tried and left out: each sprite keeps the turned part of its CFrame, and a glide only adds the place.** It is 236 ns a part for some 390, with native functions in place of Roblox's (`CFrame.new`, `+`), so what Roblox's own take isn't in it. Some 700 parts glide a frame in
  the model's crowd: 0.1 ms here, and perhaps 0.2 on that laptop, of 38.6. A slice should bring 3 in 100.
- So most of it has to be `BulkMoveTo` and what comes of it, some µs for each part. That goes by how many parts are moved.
- Every second frame would give a tenth more frames in the crowd, but others' units would move 14 times a second there, and 20 is the least that is allowed. Half of them in turns is the same for each unit, and was left out before (#554).
- **What would help is fewer parts for a unit**, as the lanes `retained` and `crowds` make them. Not tried: a unit's parts welded to one that is moved. Each new picture would have to set the welds, and nobody has measured what that costs.

## Other lanes' files

`src/view/DrawList` (`shift`), `SpriteFrame.glide` and `WorldView.glide` (places can be given, and steps too small to see add up), `Screen.frame`,
`UI.update`, `Renderer.draw`, `FarUnits` and `Turrets` (a place to wait each), and `Threads.slice`, which isn't upstream's.

**For whoever changes those:** a place to wait must not be put where a local still holds a building or a unit that may be gone after it, nor
between two writes that belong together. A long piece without one is what limits the frame, so new work of more than a millisecond needs one.

## Next

1. Nothing here is known to be worth a slice. Fewer parts for a unit would make gliding cheaper, and is other lanes' (above).
2. Less work in a picture, which helps a slow client (slice 4): the lanes that draw and show have that.
3. What glides, and `Breaks.beside` with its 4 ms, come on top of the budget. Taking them out of it gains nothing on a slow client in `tools/frame/pace`, where a budget of 5 ms was as good as 6.
4. Worlds with something behind them (`edged`): the picture behind would have to glide too, at its own speed.
