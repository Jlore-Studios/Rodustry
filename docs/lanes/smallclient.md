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

## Where it stands

Bundle 1 is pull request #707, bundle 2 is on top of it on `lane/smallclient-03-passes`. Both are checked and ready. There is no third bundle: with both in, a profile by function of the crowd has nothing left
above 0.7 in 100 that a small change could take, and of sector 27 only what the table above says. The lane ends with this.

`tools/bases/flight.txt` is the flight over sector 27 for `tools/frame/pair.sh`.

Seen by the way, on main too, and left to the lane mirror: with `plain=1 every=1`, `mode=towerDefense players=2 minutes=4 seed=31 delay=6` and `mode=survival players=3 minutes=4 seed=32 plots=10 fog=1 waits=13` have
a few buildings (a conveyor's items, the health of three) that a client with its shortcuts shows otherwise than the server for a look or two.
