# Lane: smallclient

See [LANES.md](../LANES.md). What a client does in a frame, by the many small things that other lanes measured and left out because one alone was under their bar of 3 to 5 in 100. Together
they may be worth it. The lane has `src/view`, `roblox/client`, the client's half of `src/net`, and `src/core` only where a server never goes. Its twin for the server is `smallserver`.

It began on 2026-12-25, on `main` at b0552758. Only interpreted time counts: Roblox runs no native code at the moment.

## The table: what was tried or thought of, and left out as too small

"In 100" is of the frame's script in the scene that is named, as its lane gave it. "Applies" is whether it still means something on `main` as it is.

### Built, on a branch that isn't in main

| Idea | Number | Branch, commit | Touches | Applies |
|---|---|---|---|---|
| A unit in view that only goes has its update once in 6 ticks | crowd 3 (60 frames a second); 3 to 11 **worse** with frames of 4 ticks | `thin-03-crowds` ccbd4acec | `FarUnits`, `UnitSteps` | No: #673 took its other half (who is hurt, asked once), and has a calm unit wait for the picture |
| A late client's bullets hurt nobody but the player | sector 27's crowd 3.5 to 4.5, not certain | `thin-02-hits` 4539df39e | bullets, `Damage` | Stays out: health on the screen is less true |
| A crowd's sprites slide by a step, `UVScale` only if it is another | crowd 0 to 4; Studio nothing | `recipes-03-glide` fc3c16639 | `SpriteFrame`, `PartBackend` | Stays out: measured in Studio (#655). Its `UVScale` part alone was never measured |
| Live turrets rarer: beams wait, one with a target looks half as often | sector 27's fight 0 | `horizon-04-turns` 3cc19bfc5 | `Turrets` | No: `Turrets.seldom` (#675) has its best part |
| Half of what glides moves in each frame | Studio nothing | `pace-02-glide` e6babedd0 | `Glides`, `SpriteFrame` | Stays out (#554) |
| Kept sprites of buildings | little | `retained-03-buildings` d010196ab | `Pictures`, `BlockRenderer` | Its quads and gathering are in main with `Lasers` |
| Legs as one part | Studio nothing, script 1 to 2 worse | `retained-04-moving` 0a87c6409 | `Pictures`, `SpriteFrame` | No: a crowd's legs are cells of sheets |
| A cell of a sheet with parts of its own | Studio nothing | `retained-08-cells` e6606f142 | `SpriteFrame` | Stays out (#600) |
| Few effects of a kind at one place | nothing in fights that are played | `crowds-02-throngs` 624ffae5f | `Bursts`, `Effect` | Stays out |

### Measured or reckoned, never built or thrown away

| Idea | Number | From | Touches | Applies |
|---|---|---|---|---|
| Insects' legs aren't worked out while a sheet shows them | crowd 2 to 3 (0.8 ms with the profile on) | crowds | `UnitSteps`, `LegsComp`, `Strides` | Yes |
| Turrets have one update for each picture | crowd 1 to 2, fight 1.7 | recipes | `Turns`, `Turrets` | Yes, but three frames of 4 ticks come near the reload of 18 at which shots are lost |
| `show` doesn't ask a list for shaders and images that it has none of | 3 of `show`, so 0.5 | retained | `SpriteFrame` | Yes |
| `Levels` with cells of 12 or 16 units, not 8 | 1 to 3 of `show`, so 0.3 | retained | `Levels` | Yes |
| No roundings on a client | 3 at best | rounding | everywhere | Only for `src/view`'s own copies of upstream's sums; two versions of a hot path elsewhere |
| Roundings that change nothing (`Position.within`, `floor(x / 8 + 0.5)`) | 1 | rounding | seven files of `src/core` | The lane smallserver's |
| The fog's circles only for pictures that are painted | 1.3 to 2.5, with fog | light | `FogRenderer`, `WorldView` | Yes, only in a game with fog |
| Shrapnel and lasers as one sprite each | sector 27's fight 2 to 3 | sparks | `Bursts` | Yes, much code |
| Puddles drawn cheaper | 1 to 2 by reckoning, 0 when left out | sparks, recipes | | No: leaving all of them out gained nothing |
| Hitboxes of units read in place in `QuadTree.intersect` | 0.1 to 0.2 ms of 22 | speed | `QuadTree` | Done since (`QuadTree.sized`) |
| Item bridges, all of their drawing | 2.5 of sector 27's crowded spot | overlays | `ItemBridge` | Yes, what of it can be kept isn't known |
| `OverlayRenderer.drawTop`, all of it | 2 to 2.3 | overlays | `OverlayRenderer` | Yes: in the crowd it is 5 now, below |
| The interface at 15 frames a second while nobody touches it | 5 at 1920x1080 | speed, factories | `Screen` | No: panes are polled 5 times a second since #501 |
| A pane that shows the same isn't drawn | 4 (crowd), 8 (fight) at 10 frames a second, 1 to 2 at 60 | interface | `Panes`, `arc/scene` | Not without a mark on every write, which costs what it saves |
| Chat's 267 letters kept | 0.7 at 10 frames a second, while it is read | interface | `ChatFragment` | Yes, but it is gone after some seconds |
| Belts' upright parts aren't asked for their turn | 1 at 1920x1080 | factories | `SpriteFrame` | Yes |
| A sprite keeps the turned part of its `CFrame` | 0.1 ms of 38 | pace | `SpriteFrame`, `PartBackend` | No: nothing |
| Trails in fewer pieces | 32 commands of 1,300 | sparks | `Trail` | Too few |
| Indicators: one for each degree | 2 | sheets | `OverlayRenderer` | Done (`apart`) |
| White labels of their own for flashes | none measured | retained | `Groups` | Only few units flash in a crowd now, whose bodies are cells |
| Steps and ages of sheets change every second time | 1 ms at most in Studio | retained | `Strides`, `Bursts` | Shows in slow steps: stays out |
| The collector | 2.5 for all of it | garbage | | Nothing to take |

### On nobody's table, from a profile by function

`tools/crowds/wave.txt` at 60 frames a second, 21.2 ms a frame with the profile's own cost taken off (`BY=function`), 212 of 401 units in view:

| What | ms a frame, with what it calls | in 100 | Why it may be cheaper |
|---|---|---|---|
| `OverlayRenderer.drawTop` | 1.09 | 5.1 | Works out the camera's middle nine tenths again for each of 401 units, in five calls each |
| `UnitSteps.of` | 0.50 | 2.4 | Asks each unit six things in every frame to find what is known of its type |
| `PhysicsProcess.begin` on a client | 0.52 | 2.4 | Calls `isLocal()` on each unit to find the one that is the player's |
| `EntityGroup.each` | 0.98 | 4.6 | Two passes over all units a frame, one of them `drawTop`'s |
| `UnitSquares` for five bullets | 0.25 | 1.2 | Puts all 401 units into squares, to ask five times |
| `Zones.look` | 0.22 | 1.0 | Every unit's square in every frame, for buildings that rest |
| `EntityGroup.update` by itself | 0.94 | 4.4 | Shared by all groups; the units' has a closure called for each |

## Built

### Bundle 1, what goes over all units: `lane/smallclient-02-units`

Its scene is `tools/crowds/wave.txt`, 401 units at 60 frames a second in a window of 911x416. Each is a commit of its own. In 100 are of main's frame, by
clocks around the functions (`PARTS`), which are good to 0.1; the whole frame's ratio is good to 1 or 2.

| Change | in 100 | Its switch, while the game runs |
|---|---|---|
| `OverlayRenderer.drawTop`: the screen's middle once for all units | 2.2 | none, it shows the same |
| `FarUnits`, `UnitSteps`: one loop that asks each unit less | 1.3 | none, it does the same |
| `Idle`: who is about is looked up every four ticks | 0.87 | `Idle.LOOK = 0` |
| `PhysicsProcess`: where the player's own body is | 1.48 | none, it does the same |
| `Pictures.join`: who is out of the picture is asked nothing else | 0.75 | none, it shows the same |
| `UnitSteps`: repair fields choose without a tree of all units | 3.3 | `UnitSteps.RANKS = 0` |
| `Shots`, `UnitSquares`: only the units where the bullets are | 2.9 | `Shots.boxed = false` |
| `Teams`: ten looks go through the list | 1.35 | `Teams.LOOKS = 0` |
| `Treads`: insects' legs while their sheet shows them | 1.57 | `Treads.on = false` |
| `PartBackend`: `UVScale` only where it changes | 0 here, 73 of 112 writes a frame fewer | none, it shows the same |

Whole frame, five runs in turns: 0.869, 0.871, **0.877**, 0.879 and 0.884 of main's time, so 12.3 in 100 less.

Repair fields, bullets and turrets belong together. Each of them asked for the tree of the team with 400 units, and the first to ask in a frame paid for filling it, so taking
the question from one alone only had the next one pay. `PARTS=TeamData.tree` with a trace of who calls shows that; a profile by function doesn't. So
each of the three was measured by switching it off in the bundle.

### Bundle 2, a phone's frame: `lane/smallclient-03-passes`

A slow machine has few frames, and each has four to six ticks. What comes with a tick or by the clock then weighs more: what the server says, sounds, counts. So its scene is
the same crowd with five ticks a frame: `FPS=12 MODE=towerDefense PHONE=800x360 sh tools/frame/pair.sh build/before tools/crowds/wave.txt`. In 100 are of bundle 1's frame there.

| Change | in 100 | Its switch, while the game runs |
|---|---|---|
| `EntityDeltas`: a snapshot's changes are put in by the bits that are set, and an entity's versions stay in their table | 2.4 | none, it gives the same bytes |
| `UnitSync`: most units' snapshots are read in one go | 3.2 | `UnitSync.on = false` |
| `UnitSteps`: the order for repair fields is asked every half second, and once in a frame | 2.0 | `UnitSteps.RANKS = 8` |
| `Teams.COUNT = 25` | 1.4 | `Teams.COUNT = 10` |
| `Sound.at`: a step as loud as one of the same frame isn't worked out | 0.9 | none, it does the same |
| `LightMap`: a cell's light is a vector and an alpha, not four floats of a buffer | sector 27's fight in the dark: 1.9 at 12 frames a second, 3.2 at 60 | none: of 921,600 bytes 6 were another, by one step of 255 |

Whole frame of the crowd, five runs in turns: 0.876, 0.890, **0.891**, 0.891 and 0.897 of bundle 1's time, so 10.9 in 100 less. The usual fight at that frame: 0.926, 0.929, **0.933**, 0.935 and 0.936.

The first two were found by replaying what the server sent in that scene, 354 packets, to the old code and the new, whose bytes and units were the same after each: 3.7 us an entity for
putting its bytes together are 2.1, and 9.9 for reading them 6.7.

### Thrown out

| Change | What came of it |
|---|---|
| The tree of all units noted only when somebody asks (`LateTree.put`, `EntityGroup.loose`) | 0.5 in 100, below the bar |
| `UnitSquares` passed over for few bullets | 0: the trees had to be filled then. What is in now takes the units in the bullets' box |
| Physics passed over by how far the nearest unit was | Wrong for a unit that is put elsewhere, which a spec does |
| Turrets with a target take turns to look for a better one (`Turrets.AT_ONCE`) | 0.2 in 100. With many turrets all are due at once anyway |
| Bullets asked the list of units, as turrets do | Dearer than the squares, which know already |
| `EntityIO.quick` with its questions in another order | 10 in 100 of a snapshot's reading. `UnitSync` has 33 |
| `MinimapRenderer.update` in sector 27's fight, 1.2 ms a frame | Nothing to win: it is the small map being made row by row in the first seconds after a load. Later it takes 0.01 ms |
| `Whites.get` in sector 27, up to 8 ms a frame | Nothing: Lune's stand-in reads the PNG files there, which Roblox does by itself |
| `setColor` tells Roblox only the color or only the clearness | Two of three calls change only one of the two. That is 355 of 1,060 writes a frame in the first seconds of sector 27's fight, but 25 in the crowd, and some 0.3 in 100 of the script. It needs two more methods in each backend |
| New parts in sector 27's fight, 105 a frame | Only while the pools grow, in the first seconds. Later 0.2 a frame |
| `QuadTree.intersect` in sector 27, 2.7 ms | The server's code too, so the lane smallserver's |
| An insect's own legs worked out by formula when they are asked for | Joints were a third of a leg off, since upstream's trail behind. It walks its last round now |

## The end of it: main against both bundles

| Scene | Its frame | Five runs in turns, main's time is 1 | in 100 less | ms, main | now | 95 in 100 within, main | now |
|---|---|---|---|---|---|---|---|
| Crowd of 401 units | computer, 60 a second | 0.835, 0.850, **0.851**, 0.857, 0.859 | 14.9 | 14.95 | 12.74 | 22.4 | 18.9 |
| | phone, 5 ticks | 0.828, 0.831, **0.832**, 0.833, 0.836 | 16.8 | 20.25 | 16.82 | 27.2 | 22.4 |
| Usual fight | computer | 0.888, 0.889, **0.902**, 0.912, 0.924 | 9.8 | 7.63 | 6.90 | 10.9 | 9.9 |
| | phone | 0.866, 0.871, **0.876**, 0.883, 0.891 | 12.4 | 9.63 | 8.48 | 14.9 | 12.9 |
| Sector 27's fight, tile 520, 54 | computer | 0.956, 0.956, **0.964**, 0.965, 0.973 | 3.6 | 33.91 | 33.10 | 57.7 | 56.5 |
| | phone | 0.948, 0.954, **0.956**, 0.957, 0.967 | 4.4 | 34.72 | 33.78 | 75.2 | 75.6 |
| Flight over sector 27 | computer | 0.938, 0.942, **0.967**, 0.970, 0.975 | 3.3 | 8.69 | 8.33 | 22.9 | 21.5 |
| | phone | 0.932, 0.953, **0.960**, 0.969, 0.977 | 4.0 | 7.61 | 7.15 | 27.6 | 26.3 |

Interpreted code only, on this container's computer. "Phone" is only the length of its frame: a phone itself takes three to six times as long. In sector 27's fight 8 to 10 ms of each frame are Lune's stand-in reading PNG files, which Roblox does itself, so its shares are larger there. The flight's runs are 4 in 100 apart, so read its two rows as "a little less".

What Roblox is told: `Decal.UVScale` 39 times a frame in place of 112 in the crowd (32 for 107 at a phone's frame), 24 for 46 in the fight. Parts moved are the same: 479 for 479, 485 for 484.

## The first minutes of a crowd

Studio, 280 units that nobody has seen before: 8 frames a second for the first half minute, and 95 seconds until it is as fast as it stays. Until a type has its sheets (`Strides`, `Bodies`) a unit is 20 to 30
sprites, and a sheet had 1 ms of each **frame** to be painted. The longer frames were, the longer they stayed so. What a player gets now (`lane/smallclient-04-minute`):

- **A share of the time, not of each frame** (`Breaks.PART`, 15 in 100 of how long Roblox's last frame was, at least the seconds that were asked for, at most `Breaks.MOST`, 20 ms). It is done as soon at 8 frames a
  second as at 60. Short works share a frame, where each used to wait for one of its own. All that runs beside the frames has it: sheets of units and effects, `Foresight`, the maps, a sector's preview.
  `Breaks.PART = 0` is as before, while the game runs.
- **What saves the picture most sprites is next** (`Sheets.worth`): how many units of the type the last picture had, times the sprites that each saves. It is asked again whenever a sheet is done.
- **Painting takes 28 in 100 of what it did** (`Sheets.paint`), below.
- **Types that come are painted before they are seen** (`src/view/Coming`): what the teams have, what factories are set to, the next 25 waves, and what the factories could make, in that order, a type every half second once
  the world has settled, in at most 6 of the 8 million pixels. `WorldView.EARLY = false` is as before. A body only where 4 or more of a team may come, since fewer never use it.
- **Sheets stay for the next world.** They did already: they belong to the view, which stays. New is that they make room: where there is none, those go that nobody has seen or waited for in 1,800 pictures. A type for
  which there was no room asks again later, where it used to do without for good.

### Before and after

`tools/crowds/comes.txt` with `minute` (`tools/frame/minute.luau`) is the first two minutes: 400 units walk into the view of a client that never saw any of them, and as many stay in it. Each frame lasts as long as it would on the player's
computer, so the clock goes on by what frames cost. `SLOW=4 PACE=6 FPS=real FRAME=1 MODE=towerDefense WINDOW=1920x1080 sh tools/play/run.sh tools/crowds/comes.txt`, frames a second and ms of script:

| Seconds after they come | main, 4 times as slow as the laptop | now | now, 20 s in the world before | main, the laptop | now | now, 20 s before |
|---|---|---|---|---|---|---|
| 0 to 5 | 8.8, 86 ms | 10.6, 71 | 19.0, 35 | 28, 15.6 ms | 43, 8.5 | 53, 6.9 |
| 5 to 10 | 8.2, 103 | 12.2, 64 | 16.6, 44 | 30, 15.4 | 57, 6.7 | 57, 6.7 |
| 10 to 15 | 6.4, 132 | 18.2, 39 | 18.4, 38 | 36, 12.9 | 59, 6.5 | 59, 6.3 |
| 20 to 25 | 7.6, 113 | 17.4, 41 | 18.6, 38 | 32, 13.9 | 56, 7.1 | 56, 6.9 |
| 30 to 35 | 7.2, 121 | 19.6, 35 | 19.2, 36 | 40, 10.3 | 56, 7.0 | 56, 6.8 |
| 55 to 60 | 6.4, 138 | 19.2, 36 | 19.8, 35 | 60, 6.2 | 57, 6.8 | 60, 6.1 |
| 115 to 120 | 7.6, 116 | | 17.6, 42 | | | |
| The last sheet that is needed after | more than 120 s: 4 of 18 | 18.5 s | 15 s | 36 s, one more at 46 | 12 s, one more at 36 | 10 s |

On the laptop's model it ends at the same frame in all three. Where a few tenths are between them, other checks ran beside it on this machine. Of this crowd the next waves have dagger, mace, atrax and fortress, but no nova, and the
effects of the fight come only with it: that is what is left to paint in the last column.

### What a sheet costs

Interpreted, on this container's computer, ms. 14 sheets of a wave, whose pieces were written down from the client and painted by the old code and the new. Every body's and mech's image is the same to the byte. The atrax' has 131 of
3.3 million bytes that are another, by 1 of 255.

| Sheet | Pixels | Before | Now |
|---|---|---|---|
| dagger, body | 90,828 | 33 | 10 |
| nova, body | 103,788 | 39 | 13 |
| mace, body | 139,968 | 61 | 18 |
| atrax, body | 218,700 | 83 | 24 |
| pulsar, body | 262,848 | 111 | 36 |
| fortress, body | 623,808 | 182 | 58 |
| crawler, body | 6,348 | 2 | 1 |
| nova, legs | 204,800 | 96 | 26 |
| dagger, legs | 225,792 | 91 | 22 |
| crawler, legs | 184,832 | 83 | 22 |
| mace, legs | 294,912 | 143 | 33 |
| pulsar, legs | 320,000 | 147 | 35 |
| fortress, legs | 609,840 | 257 | 54 |
| atrax, legs | 831,744 | 551 | 171 |
| all | 4,118,208 | 1,879 | 523 |

Where it goes: all but some hundredths into painting pixel by pixel. Drawing the pieces is 0.3 to 2 ms of a type (16 for an insect, which walks four rounds), making masks 2 to 11 ms, looking for the radius 1 to 6. Half of a mech's sheet was its soft
shadow, a sprite of 40 pixels drawn 90 large. What was won, in its order: a pixel that is hidden or clear is passed over at the first look, colors are vectors, an upright sprite knows each column's place beforehand, rows of a shadow
that are the same are copied, and a turned one goes from pixel to pixel by adding and only where its rows can be.

**Half the places first, the rest later: not built.** A sheet costs a quarter of what it did, so half of one saves less than a frame or two. It would show other steps for a while, and be made twice.

### The same disease elsewhere

All that has so much of each frame, whatever a frame takes, and how long a player waits for it at 60, 20 and 8 frames a second. Reckoned from the code, not measured: how much work there is, in the
third column, is from the table above for units, from seven kinds that were timed for effects, and assumed for the rest.

| What | Of each frame | For | 60 | 20 | 8 | Now |
|---|---|---|---|---|---|---|
| Sheets of units | 1 ms | 14 sheets, 1.9 s | 31 s | 94 s | 235 s | 0.5 s of work: 3.5 s at any |
| Sheets of effects (`Bursts`) | 1 ms, after those of units | 20 kinds, 0.6 s | 10 s | 30 s | 75 s | 4 s at any |
| `Foresight`, and all else beside the frames | 4 ms | 0.4 s of work | 1.7 s | 5 s | 12 s | 1.7, 2.7, 2.7 s |
| White shapes of what is hit (`Whites`) | one | 36 of nine types | 0.6 s | 1.8 s | 4.5 s | 0.6 s at most, as many as go into the part |
| The small map | 600 tiles | 250,000 of 500 by 500 | 7 s | 21 s | 52 s | 7 s: 600 for each tick of the frame, up to 8 |
| A chunk of the floor (`FloorBaker`) | 500 sprites, one chunk at a time | 3 chunks of 1,500 | 0.2 s | 0.5 s | 1.1 s | where a frame is over 25 ms as many as go into the part |
| Chunks where the camera jumped to | 30 ms | 4 to 9 chunks | | | | stays: it is long already |
| The screen's sheets (`Sheets`), a large map (`Charts`) | 10 ms | a map of 500 by 500, some 1 s | 1.7 s | 5 s | 12 s | stays: only in a dialog, and 10 ms is what a slow frame has to spare |
| The maps, once a player waits (`Later.HURRY`) | 30 ms | | | | | stays, the same reason |
| Parts that wait (`PartBackend`) | 20, up to 96 | | 0.1 s | 0.3 s | 0.6 s | stays: what is missing is made when it is needed |
| Blocks beside the view (`AHEAD`) | 30 sprites | 300 | 0.2 s | 0.5 s | 1.3 s | stays: more would make a flight's longest frames longer, and what isn't there in time comes with the view |
| Fog that units see through (`FOG_EVERY`) | every 6th | | 0.1 s | 0.3 s | 0.8 s | stays: drawing it more often costs a slow client more than it shows |
| Lights (`LIGHTS_EVERY`), canvases' overlap (`OVERLAP_SECONDS`), a floor tried again | | | | | | go by time already |
| `Shields`, `Sources`, `Images` | nothing | | | | | `Images` only sweeps, `Shields` is drawn as a whole, `Sources` reads up to six pages side by side |
| What `SpriteFrame` keeps (`WAIT`, `keep`), `KEEP`, `AGAIN` | frames until it goes | | | | | longer on a slow client, which only keeps more |

## A crowd that nothing announced, and what is left of a settled one

Studio had #719 at 33 frames a second 5 seconds after 280 units came, where main had 9.8. With types that nobody announced (`WorldView.EARLY = false`) it was 9.7 at 5 seconds and settled after 11. `SLOW=3` is close to that computer:
11.4 frames a second in the first five seconds and 24.4 in the next.

### Built: a sheet that is worth much has more of a frame

`Breaks.DEAR` (`lane/smallclient-05-dear`): a sheet that would save the last picture 200 sprites or more has 35 in 100 of a frame in place of 15, 50 ms at most in place of 20. It pays for itself: the frames after it are shorter by more than it
takes. `Breaks.DEAR = math.huge` is as before, while the game runs. `EACH=1 SECONDS=8 SLOW=3 PACE=6 FPS=real FRAME=1 MODE=towerDefense WINDOW=1920x1080 sh tools/play/run.sh`, with `comes.txt` and `EARLY = false`, frames a second in each second, three runs:

| | 1st | 2nd | 3rd | 4th | 5th | 6th | 7th | 8th | the ninth sheet after | longest frame after the first second |
|---|---|---|---|---|---|---|---|---|---|---|
| before | 7 7 7 | 18 18 18 | 12 12 13 | 11 10 11 | 12 13 13 | 24 20 22 | 18 19 19 | 23 19 19 | 7.7 7.8 7.7 s | 89 98 87 ms |
| now | 7 7 7 | 14 14 16 | 11 11 12 | 21 19 20 | 31 28 36 | 31 36 34 | 27 32 28 | 30 26 24 | 4.1 4.2 4.0 s | 93 93 84 ms |

On the laptop's model (`SLOW=1`, one run) it is at 60 after two seconds, not three. The second second is a little slower for it. A part of 50 in 100 (80 ms) and of 70 (120 ms) were done after 2.9 and 2.2 s, but with frames of 136 and 171 ms.

### Built: the one long frame as a crowd comes, and a unit as its icon until its sheets are there

The frame that Studio had at 283 to 292 ms in the second second, taken apart: 4,921 new parts in one frame, since a unit that draws itself is some 17 sprites and all of them begin in the same picture. The frame after it makes 391 `ImageLabel`s,
the same units on the small map.

`src/view/Arrivals.luau` (`lane/smallclient-07-arrivals`): if more than `MOST` units that this client has never shown are new in one picture, each is there at once as its `fullIcon`, where it is and turned as it is, until both sheets
of its type are. An icon has the cell in the color of team sharded, so any other team's cell lies on it as a second sprite, and so does that of one that is hurt: whose a unit is has to be seen. `MOST` is nil unless a host sets it (the client: 32), and is read in each picture. As they are: few at a time, a player's, a boss, one with a status that is drawn, and all in the first picture of a world. Who was drawn as it is
once never goes back. Where no sheet comes (one that flies), 8 more in each picture begin to draw themselves, and so does whoever stood in for 360 ticks. Those that stand in count as drawn for the sheets, which are painted in the same order.

What a player can see: legs that stand and weapons that don't turn, for at most those seconds. It flashes as it is hit, and its cell darkens as it is hurt. The owner's word for it: caching may be lossy with what doesn't matter.

A first way held the units back instead, 32 in a picture. In Studio the last came after 1.94 s, and an enemy that nobody can see for two seconds isn't unimportant, so it is gone, and `MinimapRenderer.comes` with it.

`comes.txt` with `EARLY = false`, `SLOW=3`, 1920x1080, three runs each beside each other:

| | longest frame of the 1st second, ms | of the 2nd | frames in the 1st second | 2nd | 3rd | the last icon goes after |
|---|---|---|---|---|---|---|
| `MOST = nil` | 242 240 206 | 72 84 62 | 8 10 11 | 23 16 22 | 26 23 28 | |
| 32 | 46 49 42 | 36 44 47 | 19 19 17 | 25 20 20 | 30 29 26 | 2.0 1.9 1.7 s |

From the third second on both are the same within what runs differ by: the sheets are there. On a computer that paints them slower they stand in for longer, and that is where seconds 2 to 6 gain. The small map's 391 labels are still made in one frame.

### Looked at and left

- **The order by what a sheet costs too**, not only by what it saves: 118, 106 and 123 frames in six seconds, for 116, 117 and 126 without. Nothing.
- **`Logic.updateEntities` isn't most of a settled crowd's frame.** It has places where the game's frame waits for Roblox's next one (`Threads.slice`), 0.4 to 0.8 times in each of the game's frames in the model, and a clock around it counts
  what Roblox does meanwhile. By a clock that stands between the slices it takes 5.2 of 14.5 ms (`SLOW=1`) and 6.6 of 15.4 (`SLOW=3`), so 36 to 42 in 100. To ask Studio: `Pace.BUDGET = math.huge` has frames without
  slices, and then a clock around a stage is right; or `app.pace.cost`.
- **What of it a client needs.** `wave.txt` at 25 frames a second and 1920x1080, each way in turns in one run, three rounds of 32 of the game's frames, ms a frame:

  | | rounds | mean | |
  |---|---|---|---|
  | as it is | 12.33 12.00 12.87 | 12.4 | |
  | calm units only glide and walk: no dust, no footfalls, no repairs, no weapon that rests | 11.71 11.02 11.68 | 11.5 | 7 in 100 less |
  | all units only glide | 12.06 9.41 11.04 | 10.8 | 13 less: no legs, no shots seen |
  | no units' update at all, they stand | 9.05 8.02 8.75 | 8.6 | 31 less, much of it since nothing moves on the screen |
  | no turrets | 14.95 11.86 12.87 | 13.2 | nothing |

  So a client needs nearly all that is left, but not in every frame: see "Units that stroll". The 7 in 100 are what is seen and heard, and a way that keeps that has been built twice: under 1 in 100 (clientunits) and 3 (thin). By function, of 17.5 ms with the profile on: `UnitSteps.step` 2.6 with
  all it calls for 227 units, `FarUnits.update` by itself 0.5, `UnitSteps.of` 0.24, gliding 0.16. The rest of the update is turrets that look for a target, 0.9, and without them the next one who asks pays for the same lists.
- A round differs from the next by up to 7 in 100 here, so of these rows only what is far apart says something.

## Units that stroll: what a client needs of the units' update

`lane/smallclient-06-entities`. Of a settled crowd's 400 units all that aren't insects are calm: nothing fades or cools down on them, and all that they do in a frame is glide and walk. In a frame that draws nothing nobody sees that. So
`FarUnits` only carries such a unit on in it, by its speed. In the frame that draws it goes and walks for both frames at once (`UnitSteps.stroll`). Where it is only goes by the clock, so it is where it always was in each picture.
The first version left it where it was in a frame without a picture. That is wrong: `Glides` moves what is on the screen in each of the game's frames, to where the game has it in that one, so a crowd would have gone at half the rate. No spec
saw it, since all compared pictures. Now one does.
The rest of its update comes every 12 ticks (`FarUnits.CALM`), or in the next frame if something happened to it. Far units go the same way, every 24. `FarUnits.CALM = 0` is as before, while the game runs. Where fewer than every other
frame draws (`Slow`, `Behind`) nothing changes, since calm units waited there already.

What had to be right, each with a spec in `UnitSteps.spec` that fails without it:

- **A snapshot** has a unit glide on from where it is: `NetClient.hears` has one that was passed over catch up first.
- **A picture that nobody expected**, after a press: `Stage` has all of them catch up (`FarUnits.settle`).
- **A turret's aim** takes `deltaX` for one frame's way. After a frame without any it would be two: `stroll` scales it.
- **A first shot, and a status,** are asked for in the frame that passes over, or they come a picture later.
- **The walk.** The others walk in a frame what they went in the last, a stroller what it goes now. So one that begins has a frame's way more to walk, and one that stops a frame's less, or it drifts, 4 units in 200 frames.
- **`hitTime` below 0** is read after all (`damageContinuous`): `UnitSteps.wake` takes off what is owed. The way of before had that fault too: a unit that began to burn flashed late.
- **Whether a unit is calm** isn't asked of one that shoots, and of the others once in `CALM` ticks. Asked after each step it made a fight's units 15 in 100 dearer.

Before they were carried in between, and without what the next section has, the switch in turns within one run, 1920x1080, two runs beside each other with the order turned around, five rounds of 80 frames each. Every round's units are cheaper than each of the other way's:

| ms a frame | the units, before | now | all, before | now |
|---|---|---|---|---|
| crowd of 401, 25 fps | 2.55 | 2.06 | 12.40 | 11.94 |
| crowd of 401, 60 fps | 2.04 | 1.47 | 10.46 | 9.79 |
| usual fight (121 units), 60 fps, four rounds | 0.60 | 0.44 | 4.66 | 4.31 |
| a fight in survival where nearly all shoot, twelve rounds | 0.71 | 0.75 | 5.70 | 5.65 |

Tried and left out: a calm unit that walks in every frame and has the rest every 12 ticks (2 to 3 in 100 of the units, 0.05 ms), and `CALM = 24` (0.2 ms more, but one on foot could cross a shock mine without its lightning).

## A crowd is rough

`lane/smallclient-08-rough`, on all of the above. The owner's word: caching may be lossy with what doesn't matter. `src/view/CrowdUnits.luau`, once `CrowdUnits.FROM` units are in view (the client: 40; nil unless a host sets it, and it can change while the game runs):

- **Between two snapshots a unit goes straight, at one speed.** So that is worked out once for each snapshot, and a frame adds it up. It is within 0.05 units of where upstream has it in every frame (a pixel is 0.25), and turned within 0.4 degrees.
- **In a frame that draws** it turns, walks, and its flash fades.
- **All else comes now and then,** in one step with the time that went by: 12 ticks with 40 in view, 48 with 160 or more. While it shoots, or a weapon reloads, 8 ticks at the most, or as soon as the weapon has reloaded. It begins and stops to shoot at once.
- It goes however often the world is drawn. Strolling only did where every other frame draws, and not on a client so late that `Slow` has it draw every third, which is what Studio's crowd is.

What a player can notice: a third less dust and fewer footfalls, weapons that turn in steps of 8 ticks, a dagger that fires 8 times for 10, a repair field up to 48 ticks late, a mine without its spark. Exact as ever: whoever is a player's, builds, mines,
falls, carries, flies or has a shield, tanks, ships, crawlers, beams, insects with their own legs, and everybody with fewer than 40 in view.

What went wrong on the way, each with a spec now: legs that went on at the old speed in the frame of a snapshot, in which a unit doesn't move at all (7 in 100 too far); a step just before a weapon had reloaded, which cost it nearly a whole period (6 shots for 10);
a whole crowd that had its update in one frame as the camera left it.

**Icons change over 32 in a picture** (`Arrivals.CHANGES`). A sheet is there for all units of its type at once, so 224 icons went in one picture, with 446 sprites that were new. Now 143 at the most, and the last icon goes as soon.

The switch in turns within one run, as main has it (`FROM = nil`, `CALM = 0`) against now, 1920x1080, five rounds of 80 frames each (four for the usual fight). Each round's units are cheaper than each of the other way's:

| ms a frame | the units, main | now | all, main | now | in 100 |
|---|---|---|---|---|---|
| crowd of 401, 25 fps | 2.27 | 0.77 | 11.04 | 9.11 | 17 |
| crowd of 401, 60 fps | 1.95 | 0.59 | 9.56 | 7.42 | 22 |
| crowd of 401, 25 fps, drawn every 9 ticks (`Slow`) | 2.10 | 0.71 | 8.40 | 6.56 | 22 |
| usual fight (121 units), 60 fps | 0.59 | 0.21 | 4.40 | 3.79 | 14 |
| a fight in survival where nearly all shoot, 60 fps | 0.64 | 0.28 | 5.32 | 4.74 | 11 |

The frame gains more than the units' part: there is a third less dust (213 effects for 338 in the crowd). The longest frame of a round is about the same, 14 to 20 ms.

## A crowd's picture waits, by the load

`lane/smallclient-09-stage` (#738). `Slow` already has a client with fewer than 28 frames a second draw the world less often, while the camera and all that goes glide on in each frame. A crowd now does so before that: the picture comes up to every 6 ticks
with 40 units in view and every 9 with 160 (`Slow.CROWD`, 0 is as before, while the game runs), each times `Load.level`. So a client with frames in time draws every other frame as ever, and it comes and goes over seconds. While the player shoots, or
their unit turns by more than 3 degrees, it is 6 at the most (`Slow.ACTIVE`), and with something in hand every other frame.

The lengths in turns within one run, a crowd of 401, 1920x1080, `FPS=real PACE=6`, `Load.forced = 1`, `Slow.STEPS` off, some two seconds each:

| at most | SLOW=3 (six each): frames a second | script in each, ms | the game's frames | SLOW=2 (three each): frames a second | the game's frames |
|---|---|---|---|---|---|
| 0 | 31.8 | 15.1 | 16.5 | 59.5 | 24.7 |
| 6 | 32.8 | 14.5 | 16.3 | 59.3 | 28.7 |
| 9 | 40.4 | 11.3 | 17.3 | 59.3 | 34.5 |
| 12 | 44.9 | 9.9 | 17.2 | 59.3 | 35.5 |

What a player can notice then: legs, turrets, effects and how units are turned have some 6 pictures a second and not 8.

Two things that went wrong first:

- 6 ticks, by the size of the crowd alone, took 16 to 37 in 100 off a frame at a fixed 25 or 60 fps. That was the fast client's gain, which needs none. On a slow one the game's frames are 3.5 ticks apart, 6 ticks are every other one, and nothing
  changed. Measure what is for a slow client with `FPS=real SLOW=3`.
- What the game's frames cost, as if every other one drew, as a second sign beside `Load.level`: in six runs it never was the larger one. With slices of 6 ms the game's frames are far apart, which `Load` counts, before they cost much. Taken out.

**In Studio it shows no gain** (2026-12-26, the coordinator, `CROWD` 0 and 9 in turns). `Slow` had taken steps of its own there: step 1 in the fight of 121 (some 30 frames a second, script 8.4 and 9.1 ms), step 2 with 400 units (18, 20.8 and
19.0 ms). With `Slow.STEPS` 0 for the trial it was 28.1 and 25.6 ms with 400, no more than the noise. It harms nothing, and is in main for the clients in between. The 30 to 41 frames above are the model's alone.

**Turrets look less often by the load too** (`Stage.LATE`, `math.huge` is as before). A late client's turrets look for a better target every 60 ticks (`Turrets.late`), but only while its frames hold more time (`Longer`), and that comes and goes at its
border: in five runs of a crowd at half of the load or more it was off at 16 of 44 looks. From half of the load on it is on now. The buildings' update, ms, in turns within one run, six rounds each: 1.39 to 1.05, 1.45 to 1.20 and 1.64 to 1.36, of a game's frame of 8 to 13.
Frames a second didn't show it.

## What is left of a picture

`Stage` of a crowd of 401 on a late client, sparing on, a picture every 9 ticks, `FPS=15`: 4.0 ms of a game's frame of 12.1. Without the units 1.6, without effects 2.9, without gliding 2.9, without turrets 3.7 (they overlap, and a run differs from the next by a tenth).
There is no single large thing in it. Looked at and left:

| Idea | Why not |
|---|---|
| A unit that walks straight on as one part, legs and body in one cell | It would halve what glides, but only 8 in 100 of a crowd's mechs are within 5 degrees of their legs and 33 within 20: their bodies aim. Cells for each angle are four times the sheets to paint, in a crowd's first seconds |
| Legs glide in every second frame of the screen, by the load | Built, `lane/smallclient-10-trails-trial`. 23 in 100 fewer parts are moved (760 to 587), the glide takes 2.1 to 2.2 ms either way, and units are 0.50 px off an even way for 0.42. Whether Roblox gains, Studio has said both ways (#554 no, #586 3 ms for half of all). Not to be tried any more: roughsprites (#740) has one sprite for a unit, which moves less than half as many |
| Bodies redrawn in every second picture, legs in each | Not built. Some 2 to 3 in 100 at best, and a unit that dies or comes has to have its file drawn at once |
| Turrets look every 120 ticks, not 60 | 0.01 to 0.2 ms |

A trap: whatever is measured just after the units were left out pays for all of them coming back. That made it look as if leaving the effects out was dearer than drawing them.

## Which methods of Roblox's a frame calls

A profile of the fight of 121 in Studio (2026-12-26): 31 to 33 ms a frame, of which Roblox's own `Present` 12.3, our script with its calls 9.0, and 2.9 of these are 105 property writes and 31 method calls. The calls alone take 1.9 ms, 60 us each, in one
row (`namecall`) that doesn't say which.

**What says it.** `CALLS=1 FRAME=1 sh tools/play/run.sh ...` counts them by the line that makes them, with the parts or the pixels they hand over (`CALLS=chain`: and through which functions). `lune run tools/namecalls` makes a place that does the same in
Studio, with the time of each. `SOUNDS=1` gives the model all of the game's sounds: without a pack a client starts none, so no lane had ever seen what they cost.

A frame of the game, `FPS=30 SOUNDS=1 WINDOW=911x416`, before and after:

| | fight of 121 | crowd of 401 |
|---|---|---|
| method calls | 13.3 → 8.9 | 17.5 → 10.6 |
| of these `BulkMoveTo` | 4.0 → 1.0 | 6.0 → 1.0 |
| parts in them | 202 → 202 | 526 → 526 |
| property writes | 181 → 173 | 593 → 583 |
| of these for sounds | 17.4 → 9.4 | 22.2 → 12.4 |
| objects made or destroyed | 6.4 → 3.7 | 4.3 → 0.6 |

- **What a frame shows no more goes in the call that moves the rest.** Each pool of sprites hid its own by a call, for some two parts each.
- **A sound that plays again keeps its point.** Each start made an `Attachment` and each end destroyed it, and its Sound changed its parent twice. Now both leave and come back together. A Sound is told only what is another than last time.
- **The filter of a pause is told only when it changes.** The game fades it in every frame, which wrote its four values each time.

What is left, a frame of the fight: `BulkMoveTo` 1.0, a sound's `Play` and `Stop` 1.4 each, `GetInsetArea` 2.0, `IsFocused` 1.0, `GetAttribute` 1.3 and `FireServer` 0.5, and an image now and then.

**What isn't known.** The model finds 13 calls where Studio counted 31. Those that are missing aren't in the client's own files as far as the model runs them: it may be Roblox's own scripts in the place (`PlayerModule` is there, nothing takes it out), or something
that only a real window does. Nor is the time explained: 200 parts at the 2.5 us that Studio once took for each (docs/lanes/speed.md) are 0.5 of the 1.9 ms, and fewer calls don't change that part. `tools/namecalls` in Studio answers both.

## Where it stands

In main, or on the way there: the two bundles (#707, #713), the first minutes of a crowd (#719), the order of dear sheets (#724) and the icons (#726). `lane/smallclient-08-rough` (#735) has the units, with `lane/smallclient-06-entities` in it, and `lane/smallclient-09-stage` (#738) the picture. `lane/smallclient-12-calls` has the calls of Roblox's methods. There is no third bundle: with both in, a profile by function of the crowd has nothing left
above 0.7 in 100 that a small change could take, and of sector 27 only what the table above says.

`tools/bases/flight.txt` is the flight over sector 27 for `tools/frame/pair.sh`.

Seen by the way, on main too, and left to the lane mirror: with `plain=1 every=1`, `mode=towerDefense players=2 minutes=4 seed=31 delay=6` and `mode=survival players=3 minutes=4 seed=32 plots=10 fog=1 waits=13` have
a few buildings (a conveyor's items, the health of three) that a client with its shortcuts shows otherwise than the server for a look or two.
So has `mode=sandbox players=2 minutes=3 seed=23 zoo=1 delay=6`: at tick 11790 a `circle-shadow` at 61.3, 15.3 is drawn from what was kept only.
