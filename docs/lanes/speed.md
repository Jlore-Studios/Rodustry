# Lane: speed

See [LANES.md](../LANES.md). The client's frame: how long our script takes for one, how much Roblox is told in it, and making
both less. [bench.md](bench.md) is about the server's tick.

## The target

Measured in Studio on a desktop PC on 2026-12-23 (viewport 911 by 416, Tower Defense, a step out from the usual zoom, 113 to
121 units, 36 turrets, a few bullets), the client ran at 20 to 28 frames a second. The target is 60 there, and 30 on a mid-range
phone. With the Script Profiler at 1 kHz, whose own cost is in it, a frame had 32.5 ms of our script, and about 17 ms more of
Roblox's own rendering, which grows with the parts on the screen, their images and what is clear.

| Studio, with what it calls | ms a frame | Studio, its own time | ms a frame |
|---|---|---|---|
| all of our script | 32.5 | WorldRoot.BulkMoveTo | 3.3 |
| Stage.game | 19.6 | SpriteFrame.draw | 1.5 |
| WorldView.show | 12.6 | BasePart.Size | 1.3 |
| Renderer.update | 7.0 | Levels.place | 1.3 |
| EntityGroup.draw | 4.8 | SpriteFrame.show | 1.2 |
| SpriteFrame.show, world and interface | 15.4 | Num.f32 | 0.8 |
| PartBackend.move | 4.1 | PartBackend.move | 0.7 |
| Logic.update | 5.7 | DrawList.draw | 0.5 |
| Screen.frame | 5.4 | SpriteFrame.tint, quad | 0.4 each |
| UI.update | 2.5 | DrawList.record | 0.35 |

So the aim is 8 ms of script a frame in that scene first, in Studio's measure, and then a phone's budget: half the speed, 33 ms a
frame. On the container of the baseline, a frame's 39 ms were Studio's 32.5, so there the aim is some 9.6.

## Where it stands

The lane is closed, with slice 12 as its last. In Studio the fight went from 32.5 ms of script a frame to 27.4 before that slice,
which then took the buildings from 1.28 to 0.93 ms and was within the noise for the whole frame. **Still open:**

- 60 frames a second there, and the 8 ms. No large gain that leaves the picture as it is was known at the end: see "What is there to gain".
- A phone's budget. Nothing was measured or done for it, neither interpreted (an iPhone) nor with `KIND=server` (Android).
- Fires, puddles, weather and units that shoot: the fight has none, so what they cost a frame wasn't measured.

## Measuring

```sh
. tools/env.sh
FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt
```

It takes under a minute, and needs what `tools/play` needs (`upstream/` and `sh tools/sprites/run.sh`). `tools/play/fight.txt` is
the scene. Any script of `tools/play` can call `measure(name, frames)`.

- **Interpreted.** Roblox runs native code on servers and on Android only, and `lune run` compiles everything to native. So
  `tools/frame/client.luau` loads the client with the bench's loader, at optimization level 2 without native code. `KIND=server` is
  a phone with Android: native where a file says `--!native`.
- `FPS=15` gives the client that many frames a second as it is measured, in place of 60. What stands every other frame depends on it.
- `BY=function` puts a clock around every function, and takes off what the clocks cost, as well as that can be told. It says where
  to look. Whether something is faster is for the stages to say, which the plain run prints. `BY=memory` counts kB made instead,
  and `ROWS=100` prints more of them.
- **Compare before and after on one machine only**, in turn: before, after, before, after. A container's speed changes by a third
  within minutes, and not alike for all code. So hold the stage that a change is about to one that it leaves alone, as
  `WorldView.show` to `Logic.update`: that ratio stays within some 5%. The yardstick, the same small work timed after each frame,
  says roughly how fast the machine was, within 15%, and does not carry over between machines.
  A change of less than a tenth of a frame can't be told from three runs of each: the same code took from 13.5 to 17.5 ms in runs
  one after the other, with the same yardstick. Take six of each in turn, or go by the function's own row in `BY=function`. The counts, and the stages' shares
  of a frame, do carry over. Run nothing else meanwhile.
- **What Roblox was told** is counted, not timed: Roblox's objects are light stand-ins (`tools/frame/standins.luau`). In Studio a
  part moved cost about 2.5 µs and a part sized about 2.6 µs. The counts are the same in each run.

### The same picture

`tools/play` is deterministic: the same script gives the same bytes. So a change that must not change the picture is held to that:

```sh
MODE=towerDefense WINDOW=911x416 WORK=$PWD/build/before sh tools/play/run.sh tools/play/fight.txt $PWD/build/before.png
# make the change, then the same with "after"
for i in 1 2 3; do cmp build/before/shown$i.json build/after/shown$i.json; done
```

It takes three: `before.png`, `before-a.png` and `before-b.png`. `shown1.json` in the WORK folder is every object on the screen
with its place, before a browser draws it. Where they differ, look at the pictures: two sprites on levels of their own that don't touch, for example, are no difference to the eye.

## The baseline

The fight, on a container's Xeon: 121 units, 36 turrets, 12 of them shooting, 0 to 19 bullets at a time. 1,698 commands of the
world's draw list become 1,478 sprites, and 604 of the interface's 505.

| With what it calls | ms a frame here |
|---|---|
| a frame (the middle one: 39.0, some 60 yardsticks) | 44.0 |
| Logic.update | 9.9 |
| Stage.game | 23.7 |
| Renderer.update | 10.2 |
| EntityGroup.draw | 7.8 |
| WorldView.show | 13.5 |
| Screen.frame | 8.7 |
| UI.update | 4.8 |
| SpriteFrame.show, world and interface | 17.2 |
| PartBackend.move | 2.7 |

Roblox was told, a frame: 1,346 parts moved, 522 parts sized, 140 parts colored, and on the interface 157 labels colored, 151 given
another part of their image and 121 sized and placed.

## Done

1. `lane/speed-01-fight`: the scene, the way to measure it, and this baseline.
   - `tools/play` keeps the packed sprite pages in `build/play/images` between runs, which saves 10 s each. They are made again
     when the sprites or the code that packs them change.
2. `lane/speed-02-sprites`: a sprite of the world costs half as much. `WorldView.show` over `Logic.update` went from 1.42 to 0.94:
   some 13 ms a frame to 9.
   - `SpriteFrame.draw` reads a plain sprite's bytes itself, in place of eight calls to the list, and keeps what a texture shows
     by its texture coordinates (`Quick`). Anything with a shader, a mix color, a skin, a transform or a scissor goes the old way.
     A quad of one color makes no tables.
   - `Levels.put` takes the box a sprite is within, and looks at large sprites only if there was one.
   - `PartBackend.move` makes each CFrame in one call in place of three and two products.
   - A sprite may stay an eighth of a pixel off its place, its size or its turn (`WorldView`'s STILL): 54 fewer moves a frame, and
     more when things move slowly. The error doesn't add up, since it is measured from what Roblox was told last.
   - Pictures before and after differ in 160 of 379,000 pixels at most, all single pixels at edges.
3. `lane/speed-03-interface`: the interface costs 0.44 of what it did. `Screen.frame` over `Logic.update` went from 0.81 to 0.38:
   some 8 ms a frame to 3.5.
   - **In a game, the interface has every other frame, and 30 a second at most** (`Screen.turn`). Between them it stands, and its
     sprites stay. That holds however few frames a second there are. It has one at once
     when a key, a button, a finger or the wheel changes. It has every one while the mouse moves over it, a finger holds something
     in it and for a second after, an element has an action (it fades or slides), a field is written in, or a dialog or the menu
     is up. `Time.delta` and the frame's length are then those of all the frames since its last, so what goes on in it takes as
     long as it did.
   - `ScreenBackend` tells a label its place, size, turn, ZIndex and part of its image only when they change: 230 properties set a
     frame in place of 1,100.
   - A letter seen before takes its pool from its texture coordinates (`SpriteFrame.quad`'s Printed), and makes no table.
   - Pictures: the same to the byte with the interface drawn each frame. With every other frame, 31 pixels of 379,000 at most differ, by
     1 of 255.

4. `lane/speed-06-far`: the units far outside the view (`src/view/FarUnits.luau`). With the camera away from the fight
   (`look(20, 12)` in the script), and `FPS=15`, `Logic.update` went from 10.9 and 10.6 to 7.7 and 7.3 ms a frame. At 60 frames a
   second it went from 9.8 to 6.5, in one run each.

5. `lane/speed-07-glide`: the world is drawn in every other frame (`Stage.game`). `Renderer.update` and `WorldView.show` together
   went from 18.3 to 10.6 ms a frame, with a gliding frame's 1.4 in it.
   - In a frame where the world rests, the renderer moves its camera and doesn't draw. What units, bullets and the other entities
     drew last goes as far as they went since (`SpriteFrame.glide`). For that the draw list says whose each sprite is
     (`Batch.own`).
   - **Two halves**: the interface has its turn while the world rests (`Turns.luau`, `Screen.turn`). So the two costly things don't
     meet in one frame.
   - It never rests twice in a row, nor in a frame with a press, as a chunk of the
     floor waits to be baked, with `pixelate`, or as something drew into its list between two frames. A camera that moves has the
     world drawn a little past the view's edge (`Camera.margin`), as far as it will have gone by the next frame and as far again.
     Where it went further, the world is drawn. Under light, weather or a planet's sky, which go by the edge, a moving camera has
     it drawn in every frame.
   - `Stage.RESTS = false` draws it in every frame. Pictures are then the same to the byte.

6. `lane/speed-08-logic`: what else can wait for the frame that doesn't draw the world (`Turns.luau`). `Logic.update` 11.1 to 9.0 ms
   with 20 frames a second, 10.0 to 6.9 with 60.
   - Units in view have the rest of their update in the frames between, for both (`FarUnits.update(waits)`), which moves work away
     from the frames that draw. Never twice in a row.
   - **No rest depends on how long a frame takes.** Until this slice nothing rested with fewer than 14 frames a second, and that
     was a cliff: whoever fell below it did all of the work in each frame, took twice as long, and never got back. In Studio the
     fight had 11.7 frames a second with the limit and 24.2 without it in its way. If you add something that waits or is left
     out when frames are late, it must save less than what lies between its two limits, or have none.
   - With a camera that moves, the world rests up to a quarter of the view's height in two frames, not an eighth: a slow
     client's camera goes further in each frame.
   - So do the teams' statistics (`Logic.updateTeamStats`).
   - `PhysicsWorld.update` returns at once where no body may be pushed, as in most layers of a client. That changes nothing.
   - With `Stage.RESTS` off, nothing waits.

7. `lane/speed-09-detail`: fewer things drawn. The world has 620 commands a frame, of 880. `Renderer.update` 5.4 to 4.0 ms and
   `WorldView.show` 4.5 to 3.8, with 20 frames a second, once `Detail` has seen a second of them.
   - **Units around the view** of which nothing can show aren't drawn (`src/view/Reach.luau`, by `DrawList.sees`). Upstream goes
     by a clip size of 96 units for a dagger 12 wide. This changes no pixel, at any rate. `Reach.spec` draws every unit of the
     content in 60 poses and holds each sprite to the bound: run it after a change to what a unit draws.
   - **Small dust, smoke and casings** thin out while frames are late (`roblox/client/Detail.luau`): one of two is made with fewer
     than 30 frames a second, one of four with fewer than 25, and all again from 34.
   - To measure it, run the fight for some seconds first: `measure("run-up", 120)` before the last line of `fight.txt`.
8. `lane/speed-10-logic`: work that was done again though nothing had changed. No pixel changes. By `BY=function`:
   - **The chat's lines keep their layout** (`ChatFragment`'s `lineOf`) until the text, the place, the width or the font changes:
     0.90 to 0.14 ms a frame. Java lays each message out twice in each frame.
   - **A snapshot's numbers are read where they lie** (`DataInputStream`'s `take`), from a stream that is a plain
     `ByteArrayInputStream`: `NetClient.entitySnapshot` 1.39 to 0.86 ms.
   - `Teams.updateTeamStats` and `FarUnits` ask less of teams and units that have nothing: some 0.1 ms each.
   - Tried and left out: a short way in `SpriteFrame.quad` for upright letters (no gain), and the units' tree built only when
     somebody asks for it (the minimap asks in half of the frames, so 0.2 ms at most).
9. `lane/speed-11-rings`: a ring whose line is wider than its radius, as each hit's begins, is one circle (`SpriteFrame`'s
   `dotAt`). Its 11 sides cross themselves, and each was four wedges: 44 parts for a dot of 5 to 8 pixels. Parts moved a frame
   went from 866 to 823, wedges given a size from 24 to 11. **In Lune this gains no time**: five pairs in turn gave a median of
   14.70 ms before and 14.77 after. What Roblox itself saves can only be measured in Studio. 3 pixels of 379,000 differ in two of the three pictures, by 20 of 255 at most.
   - Only a ring that goes all of the way around, in one solid color. A larger one is one rectangle a side, as before.
   - Tried and left out: one indicator for all enemies in the same direction, to a quarter of a degree. It saved 8 of 42.
10. `lane/speed-12-steps`: what of the simulation can wait. `Logic.update` 8.0 to 7.0 ms and a frame 22.3 to 21.3, the medians of three
   pairs that ran side by side with 20 frames a second, better in each.
   - **A client's turrets** have their update in the frame that draws the world, with the time of both (`src/view/Turrets.luau`, by
     `Logic.updateBuildings`): the buildings' share 1.6 to 1.2 ms. Not those that a player controls, that have a beam or another
     `updateTile` of their own, or that reload in under 18 ticks. In 400 frames of the fight they shot 128 times and not 124, with 236
     bullets and not 232.
   - **A weapon at rest** isn't asked where its bullet would leave it (`Weapon.update`). That changes no state, on a server either: units
     4.0 to 3.5 ms.
   - **Left in every frame**, since all of it is some 0.5 ms and it would look worse: bullets (their first step is none and their
     last is cut short, so with longer steps they end before their target, and they would stand while all else glides), and with
     them their collisions; effects, whose timing would double for 0.03 ms; fires, puddles and weather, of which the fight has none.
   - **Conveyors** and what else hands on items pass one an update at most. With 20 frames a second a titanium conveyor, 11 items a
     second, would back up on the client alone. Buildings far away or at rest are the lane `bases`'s: its work can go into the same
     hook.
   - Pictures can't be held to the byte here: a shot that comes a frame later shakes the camera at another moment.

## Where a client differs from upstream

- **The world** is drawn in every other frame, and what moves glides between (`Stage.game`, 5. above). What only a new drawing
  shows, such as a leg's step, a turning weapon or an effect that grows, changes at half the frames a second. `Time.delta` as it
  draws is that of both frames.
- **Units in view** (`FarUnits`): their weapons, legs and timers go on in every other frame, by what went by in both. Where they
  are and how they are turned is as ever in each. What shoots, holds a beam, draws a trail, builds, mines or falls, tanks and
  players don't wait. **The teams' statistics** (what `Units` searches, and what is counted) are up to two frames old.

- **Turrets** (`Turrets`, 10. above) turn and shoot in every other frame, the one that draws, so a shot and its sound come up to a
  frame later.
- **Far units** (`FarUnits`, by `Logic.updateUnits`, which only the client's entry script sets, and only in a server's game). A
  unit more than 4 tiles outside the view takes its place and turn from the snapshots in every frame, as upstream's. The rest of
  its update comes every 24 ticks, with `Time.delta` and its way being those of all the frames since: its weapons turn, its legs
  walk, its steps raise dust and shake the view. Upstream does the same with as few frames a second. What shoots, builds, mines or
  falls, players' units and tanks have every frame. So the shake of a heavy step far away can come 0.4 seconds late, and chance,
  which all effects share, falls another way. With `FarUnits.SPAN` at 0.01 every unit is due in every frame, and pictures are the
  same to the byte.
- **Dust, smoke and casings** of late frames are fewer (`Detail`, 7. above). Hits, shots and blasts are all there.
- **The interface** has every other frame (`Screen.turn`, 3. above).

## What is there to gain

The profile is flat: no function has more than 2 ms of its own, few more than 0.8. Of 22 ms a frame here (20 frames a second),
`Logic.update` is 7, `Renderer.update` 4, `WorldView.show` 3.8, the interface 3 and the rest 2.5.

- **What Studio says** of 27.4 ms of script a frame, on 2026-12-23: `Stage.game` 13.7, `Logic.update` 8.1, `Screen.turn` 2.8. A frame
  there is our script plus a constant: Studio's own 10 ms, which a player doesn't have, and some 6 to draw the world. Telling
  Roblox nothing at all would save 5 of 49 ms, nearly all of it our script's. So only less script helps.
- **By kind of frame**, 60 frames in each of three runs: one that draws the world takes about 14.5 ms, one that draws the
  interface 15.5, both 24, neither 9.5 (only 5 of 60, so a rough figure). The simulation runs in all of them. By these, the world
  in every third frame, not every second, would save some 0.8 ms of 14.7, and what moves by itself would step more coarsely.
- `QuadTree.intersect`, 0.8 ms with the functions timed. Most of it is needed. The 1,380 calls for a unit's hitbox could be done
  in place, as for buildings (`tileSize`), for an estimated 0.1 to 0.2 ms.
- The interface as a drawn list: no frame is the same as the last. Of 623 commands some 420 are, but the first that differs is the
  14th: the minimap's 121 units, which do move, come before nearly all else. To skip the rest its order and overlaps would have to
  be kept, for 0.5 ms at best.
- The interface could have 15 frames a second in place of 30 while nobody touches it (`Screen`'s STANDS). That gains only above 30
  frames a second, some 2 ms a frame at 60, and its bars would move in coarser steps.
- What a draw command costs, about 14 microseconds from `UnitType.draw` to `PartBackend`, is spread over many functions.

## Setting up

Where Maven Central refuses the container with 429, Gradle can take its mirror: an init script in `~/.gradle/init.d` that puts
`https://maven-central.storage-download.googleapis.com/maven2/` first. A 404 it got meanwhile is remembered for a day, in
`~/.gradle/caches/modules-2/metadata-*`.
