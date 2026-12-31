# Lane: horizon

See [LANES.md](../LANES.md). A client's buildings that nobody sees. [bases.md](bases.md) is about buildings that rest and those that take turns, on which this
builds, [speed.md](speed.md) about the client's drawing, [network.md](network.md) about what a server sends of buildings.

## The target

60 frames a second. In Studio on 2026-12-24, in Serpulo's sector 27 with 14,833 buildings that are updated, standing at the core, a frame had 29 to 32 ms of script:
`Logic.updateBuildings` 21.7 and the power graphs 1.5. All of our script may take 6 ms on average, so the buildings and their power get 2, however large the base is.

## Measuring

```sh
. tools/env.sh
lune run tools/bases/awake                                  # what is awake on a client, by kind and by distance from the view. 40 s
lune run tools/bases/awake --length 4                       # the same with 4 ticks a frame, as a slow client has
sh tools/before.sh origin/main
lune run tools/bases/pair build/before --client 1 --length 1    # a client's updates against another checkout's, in turn. A minute
FRAME=1 BY=none FPS=15 MENU=1 MODE=campaign SECTOR=serpulo-27 WINDOW=911x416 sh tools/play/run.sh tools/bases/entering.txt    # what comes into view, against the server
FRAME=1 BY=none FPS=30 MENU=1 MODE=campaign SECTOR=serpulo-27 WINDOW=1920x1080 sh tools/play/run.sh tools/bases/differ.txt     # all in a wide view, against the server
BY=kind FPS=30 sh tools/bases/client.sh                     # the whole client on a server of its own. A minute
```

`awake` and `pair` play a client that hears nothing of a server. `client.sh` has one, whose snapshots wake buildings.

## What is awake, and where

Updates in a frame of one tick, by the distance from the view's edge in tiles, on main at 55915577. The view of the first two is 60 by 34 tiles, that of the last 160 by 90, which
is a window of 1920x1080 drawn out as far as it goes.

| | in view | to 10 | to 20 | to 40 | to 80 | beyond | all | ms here |
|---|---|---|---|---|---|---|---|---|
| **At the core**: stand there | 1 | 120 | 326 | 210 | 211 | 13,965 | 14,833 | |
| updates | 1 | 26 | 14 | 5 | 6 | 559 | 610 | 10.7 |
| **The most crowded place**: stand there | 369 | 326 | 322 | 458 | 1,596 | 11,762 | 14,833 | |
| updates | 56 | 44 | 5 | 15 | 42 | 444 | 606 | 10.9 |
| **Drawn out over it**: stand there | 1,654 | 449 | 278 | 666 | 2,535 | 9,251 | 14,833 | |
| updates | 246 | 60 | 10 | 23 | 90 | 346 | 774 | 13.6 |

By kind, at the core: bridge conveyors 96, illuminators 52, mend projectors 41, bridge conduits 39, liquid routers 39, blast drills 32, water extractors 26, unloaders 22, cores 21, distributors 16,
impulse pumps 14, junctions 14, mass drivers 14, force projectors 12, and 170 of 34 other kinds.

Three things follow:

1. **Nearly nothing of it is near.** Within 10 tiles of the view are 27 of 610 updates at the core, 100 of 606 in the most crowded place, 306 of 774 at the widest.
2. **The updates are only half of it.** A frame of 18.0 ms has 10.7 of updates, 1.0 of power graphs, and 6.2 to ask the others whether they may rest, settle them and walk past them. With 4 ticks
   a frame it is 47.4: 25.5, 3.9 and 18.0. So a building that nobody sees must not be looked at at all, not even to pass over it.
3. **What leads into the view is short.** Items and liquids go from hand to hand (conveyors, bridges, routers, junctions, gates, conduits) until they come to something whose contents the
   server sends. With such chains, and with what reaches into the view, 491 are live at the core, 1,342 in the crowded place, of which 369 are in view, and 2,885 at the widest, of which 1,654. So a
   belt that leaves the view can go on to its true end, and nothing has to stand in for it.

## The design

On a client in a server's game only. On a server and in a world of one's own nothing changes.

**A building is either live or stands still** (`src/view/Horizon.luau`, whose head says who is live). One that stands still has no update, isn't asked for one, isn't settled, and its own time doesn't pass.
What the server sends of it is still written into it, and whoever builds, breaks, turns or configures it does so as ever.

- **`Idle.only` is the list of the live ones' places** in `Groups.build`, in order, and `Idle.live` says it by place. `EntityGroup.update` goes over that list alone, and so do `tidy`, `lengthens` and
  `release`. `Idle.came` and `Idle.gone` keep both right as buildings come and go, and tell `Horizon` who that was (`news`). Nil, as on a server, means all.
- **`Idle.raise`** has one be live: awake, and owed nothing. **`Idle.lower`** has one stand still, settled up to then. `Idle.stands` says whether it does.
- **Near** goes by squares of 8 tiles, at once, as the view moves. **The rest** is found by a walk of 60 steps a frame. It is a coroutine whose locals are the world's, kept in `idle.known` with all
  else that this knows, so that it goes when the world does.
- A live one far from the view still takes the turns that `FarBuildings` gives it.
- **A chain goes on over what isn't in the group**: gates and sorters have no update, and an empty conveyor sleeps after a second. A bridge learns who leads to it only when that one is updated, so the walk looks for it.
- A block snapshot of one that stands still is read without a comparison (`IdleSync`), and wakes who waits for it.

**What comes into view** goes on from where it stood. What the server sends (turrets, crafters, generators, storage) is at most a round of snapshots old, six seconds. The rest (belts, bridges, junctions, conduits)
stood still since it was last live: a belt with items on it still, in line with its neighbors, but perhaps not what the server has by now. So the client asks (slice 5).

### What a player could notice, and which slice sees to it

| | |
|---|---|
| A belt that leads out of the view backs up into it, one that leads in runs dry | done: the chains, `Horizon.spec` |
| Belts in view slow down as a boost from outside ends | done: by range |
| A display stands still | done: processors, over memory cells too |
| Shots off the screen can't be heard | done: turrets are live to 400 units from the view, where a shot has a tenth of its volume. Further ones are silent now |
| One that comes into view makes up for minutes at once | done: it is owed nothing |
| A belt is empty that is full on the server, or the other way round | done, slice 5: the client asks. `Asks.spec`, `Shown.spec` |
| A wall looks damaged that was mended | nothing to do: the server tells of health wherever it changes. 0 of 116 are off in `tools/bases/entering.txt` |
| A flight over the whole base: how long until all is right | done, slice 5: at a unit's speed before it is seen. After a jump as long as the way there and back |
| A full pipe's liquid isn't where the server has it, by a tenth or two of what the pipe holds | stays: it sloshes there as well, by another beat |
| Long frames: the power graph of 5,000 consumers | done, slice 3: `FarGraphs.spec` |
| The view drawn out over the most crowded place | nothing to gain here, slice 6: the buildings are 5% of that frame |
| Menders and overdrive projectors start to glow only as they are seen | done, slice 6: `ease`, `Horizon.spec` |
| Belts and turrets run slower for up to a second after a jump, until a projector's next boost | done, slice 6: it boosts at once, `Horizon.spec` |
| What hums outside of the view falls silent | nothing to do: it hums on as it stood still, `Horizon.spec`. With and without this, at seven places, 69 of 74 volumes are within 0.02 of each other, and the other five, all of drills, within 0.19 |
| What was set from afar is forgotten | nothing to do: `Horizon.spec` |
| Fires, units that a factory or a core makes, a core's items, statistics | nothing to do: they are entities or a server's packets, and no building's update has a part in them on a client. Cores are always live |
| The minimap | nothing to do: it has what stands where, not what it does |
| Pumps, extractors, drills and landing pads hold other amounts for a few seconds after a jump, a third less at most on average | stays for those on no pipe. Those that have water from one or give it to one are asked for since #667, for they stayed behind for a minute, and drills at a belt since `lane/mirror-10-looks`, for they put what they had onto it |

## Slices

1. `lane/horizon-01-awake`: `tools/bases/awake`, the table and the design above. Nothing in the port changes.
2. `lane/horizon-02-stand`: what nobody sees stands still.
   Before is main at 55915577. `tools/frame/pair.sh build/before`, three runs each, one of them with `SWAP=1`, ms a frame of our script, interpreted:

   | a client | before: mean, middle, 95 in 100 | now | of the time |
   |---|---|---|---|
   | sector 27 at its core, 30 frames a second | 62.3, 61.9, 89.2 | 17.2, 13.5, 35.4 | 0.269 |
   | | 60.9, 57.8, 81.8 | 17.9, 14.8, 34.1 | 0.268 |
   | | 71.3, 67.4, 106.1 | 20.1, 15.8, 38.5 | 0.275 |
   | `tools/factories/client.txt`, halls on the whole screen | 23.5, 22.1, 31.7 | 17.2, 16.7, 23.3 | 0.741 |
   | | 23.5, 23.2, 29.9 | 17.5, 16.8, 23.3 | 0.745 |
   | | 24.1, 24.2, 29.9 | 17.7, 17.3, 23.8 | 0.738 |
   | `tools/play/fight.txt`, 36 turrets, all near | 26.8, 24.7, 38.5 | 26.8, 24.7, 37.4 | 0.997 |
   | | 25.0, 22.9, 33.8 | 25.1, 23.2, 35.5 | 1.003 |
   | | 24.9, 24.2, 34.4 | 25.7, 23.9, 38.3 | 1.041 |

   The buildings and graphs alone (`tools/bases/awake`, ms a frame, 60 frames a second; one run, with other work on the machine):

   | from | mean | middle | 95 in 100 | longest | live |
   |---|---|---|---|---|---|
   | the core | 2.5 (before 18.0) | 0.8 | 8.8 | 11.5 | 491 |
   | the most crowded place | 4.1 (19.0) | 2.0 | 16.0 | 21.7 | 1,342 |
   | drawn out over it | 6.1 (19.7) | 4.5 | 16.7 | 18.9 | 2,885 |
   | a flight, 8 units a frame | 3.7 | 2.1 | 13.8 | 40.1 | |

   The long ones are nearly all one power graph with thousands of consumers, which has its update every eighth tick: slice 3.
   The server's hashes are main's: 40 updates of `tools/bases/pair` (bb974f1e-60bc72, 1.003 of the time), and every ten ticks of `tools/bases --stir`.
   Start two `pair.sh` some seconds apart: two whose process numbers follow each other take the same port.
3. `lane/horizon-03-graphs`: a power graph keeps what those need that stand still, as it did for those that rest (`PowerGraph.apart`). It asks one of them when it
   is new to the graph, and again after a snapshot, a boost, a change of it or of the graph. In a distribution it is passed over, and gets its status as it becomes live.
   Asking has it look at itself first (`updateConsumption`), since it has no update that would: in slice 2 all that had stood still since the join counted as needing nothing.
   In sector 27 the large graph then needs 15,195 a tick on the client and 15,600 to 16,250 on the server, and 0 in slice 2. A small one is 25% off: what its
   pumps and extractors hold isn't sent. And `Idle.lower` makes up no time any more for what the camera leaves behind.

   | | slice 2 | now |
   |---|---|---|
   | the longest update of the graph of 7,977 buildings, ms | 15.5 | 0.7 |
   | a jump of the camera over 170 tiles, the frame's buildings and graphs, ms | 31 to 60 | 12 to 16 |
   | the client at its core, 30 frames a second: mean, middle, 95 in 100 | 18.3, 15.2, 37.5 | 14.1, 13.7, 20.9 (0.795) |
   | | 18.0, 14.0, 34.8 | 14.2, 14.1, 20.4 (0.826) |
   | | 19.9, 17.1, 39.5 | 15.9, 15.4, 24.7 (0.778) |
   | `tools/bases/fight.txt`, 20 frames a second | 130.4, 128.3, 169.6 | 128.1, 128.1, 181.0 (0.983) |
   | | 127.5, 124.8, 169.4 | 122.3, 116.7, 187.8 (0.895) |
   | | 125.6, 125.5, 164.1 | 124.8, 120.6, 177.9 (0.984) |
   | the same, alone on the machine, 200 frames in place of 60 | 111.5, 105.0, 153.0 | 105.8, 98.4, 155.6 (0.957) |

   `tools/bases/fight.txt` is the most crowded place there is on that map, tile 520, 54, with a hundred units that shoot. `Logic.updateEntities` takes 24.9 ms in it: buildings 8.5,
   units 6.6, bullets 7.7 (their update 4.6, `collide` 2.5, `updatePhysics` 0.6), effects 0.7, fires and puddles 0.5, graphs 0.3. The bullets are lane clientunits'.
4. `lane/horizon-04-turns`, which isn't to be merged: what the live turrets could save. Tractor beams and point defense wait for the frame that draws, a turret with a target looks
   half as often for a better one, and one out of the view has its update every 16 ticks. The buildings of `tools/bases/fight.txt` take 8.1 ms for 8.8 at 30 frames a second, but the
   whole frame 1.050, 1.041 and 0.961 of the time, and the base and the tower fight 1.00: it is lost in the noise. A turret's update is some 100 µs, a quarter of it the search for a target and a
   quarter its shots. Also tried: no bullet for a shot that passes the view by. It takes a quarter of the bullets away and 0.2 ms, since those that cost seek their target
   (some 70 µs an update each, of salvos, swarmers and zeniths): that search is lane clientunits'. The rest of `updateEntities` there is units 6.6 and bullets 7.7 ms, theirs too.
5. `lane/horizon-05-ask`: what comes into view is asked of the server. `Horizon` notes each belt, pipe, bridge and the like that becomes live and stood still, `src/view/Asks` asks for up to 256 at once and
   320 a second, those near the view first, and `src/api/Shown` answers the intent `showBuildings` with one `blockSnapshot`, which arrives and stays in order with what turns and sets buildings.
   Chains are asked for as well: else a gap would come out of them seconds later.
   - **A turn that crosses the answer**: a player's own turn is on their client at once, and the server tells everyone but them. An answer written before it came would undo it for good. So who turns or sets
     what they were shown in the last 5 to 10 seconds is shown it again.
   - **Not asked for**: one that is live already as the view reaches it, since its items would jump back by the way there and back, and one that has just left the view. An empty belt sleeps, and is asked for.

   `tools/bases/entering.txt` lays two belts and a pipe of 60 tiles far from the view, starts them, and goes there. How many of some 90 buildings in the view are off, 15 frames a second:

   | | without: items, liquid | asked: items, liquid |
   |---|---|---|
   | after a jump, at once | 10, 31 | 10, 31 |
   | 8 ticks on | 10, 31 | 0, 0 |
   | 240 ticks on | 21, 18 | 0, 8 |
   | a flight along them at 3 units a tick, the most at any time | 34, 17 | 0, 21 |
   | at 8 units a tick (60 tiles a second) | 36, 30 | 6 for a moment, then 0, 22 |

   A client at the core takes 0.987, 1.051 and 1.012 of the time, one in flight over the base 0.974, 1.017 and 1.025. An answer of 256 belts takes the server 1.6 ms, interpreted, and is 10 KB.
6. `lane/horizon-06-wide`: the view drawn out, and what else is off as it moves.
   - **No budget for the live ones.** In `tools/bases`' sector drawn out to 160 by 90 tiles 2,885 are live and take 13.6 ms of a frame of 277 (30 frames a second, interpreted), and in a window of
     911x416 1,379 take 5.9 of 74. The rest is drawing: `Renderer.update` 117 and `WorldView.show` 137 of the 277, with 310 new parts in every frame of a view that stands still.
     In `tools/play` a `pass()` doesn't draw until its last frame, so after a change of the zoom the view is what it was: `pass(1)` first.
   - **`tools/bases/differ.txt`** compares each building in the widest view with the server's, field by field. Right after a zoom out 290 of 3,723 ran at 1 where the server's ran at 2.5,
     since the domes that boost them had stood still. Now none does. After five seconds the same few kinds are off as on a client whose buildings are all live.
   - **`ease`**: a mender or an overdrive projector that becomes live has its glow, its light and its reach at once where they would have come to by now, and an overdrive projector boosts what it
     reaches, once, with its charge left as it was: all that boost in one tick would do so from then on.

   | `tools/bases`' sector, 911x416, 30 frames a second | before | now |
   |---|---|---|
   | updates of mend projectors a frame, in the 30 frames after a zoom out to 160 by 90 tiles, and in the next 30 | 849, 252 | 86, 32 |
   | the buildings' frame as the view jumps, six places, three runs each, ms: mean, longest | 10.4, 17.3 | 10.2, 18.7 |
   | the longest one in the 30 frames after it: mean, longest | 10.7, 17.1 | 8.6, 18.1 |
   | the client at its core: mean, 95 in 100 | 11.2, 16.6; 11.2, 18.6; 11.4, 18.1 | 11.2, 17.1; 10.7, 14.9; 11.4, 18.5 (0.999, 0.958, 1.009) |
   | in flight over the base | 19.2, 42.6; 19.6, 41.3; 20.0, 41.8 | 19.6, 41.0; 19.3, 39.0; 20.5, 42.2 (1.040, 1.000, 0.996) |
7. `lane/fast-idle-01-turrets`: what a client's pass over its buildings needn't do. In a quiet base its turrets have about one update a frame altogether: those without a target rest, those out of reach of the view
   have one every 8 ticks or none, those with a target one in the frame that draws. What the profile has under Turrets and EntityGroup there is mostly the asking, once a frame for each building that is awake, belts included.
   - **Not asked**: a block whose buildings never wait (belts, routers, cores) is known by its block (`Idle.always`), and `Groups.build` goes on to its update. Every 8th in a row is asked all the same, so that a long
     frame has places where it may wait.
   - **In view, in the frame that draws**: crafters, drills, extractors, generators, menders, shields, unloaders, landing pads and phase conveyors, with the time of both frames, as turrets with a target have it.
     The host says so (`Turns.spares`).
   - **Tried, and not done**: the same for liquids' routers, bridges, tanks and pumps. It saves as many updates again, which are cheap, and a router was 0.04 of its tank off as the view came to it at 11 units a tick
     (0.006 before), with jumps of as much where the view's edge crosses a line of pipes. Overdrive projectors: a boost would end before the next. A margin of 16 to 40 units in place of 80: next to nothing on top of this.

   A frame of `tools/bases/awake`, at 1 tick a frame, before and now:

   | | awake or not | asked for | updates |
   |---|---|---|---|
   | a factory of belts at the core (`--factory 14`) | 552 | 208.3, 22.7 | 208.3, 208.3 |
   | the base at its core | 491 | 64.9, 29.3 | 64.7, 62.2 |
   | its most crowded place | 1,342 | 132.0, 93.5 | 131.9, 121.9 |
   | drawn out over that | 2,885 | 267.4, 217.5 | 267.3, 224.7 |
   | the fight of a hundred units | 451 | 213.6, 121.9 | 205.6, 178.7 |

   `tools/bases/pair`, main first and then this first: the crowded place 0.981 and 0.968 of the time, the fight 0.954 and 0.887, the factory 0.959 and 0.930. Not measured in Studio.
