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
stood still since it was last live: a belt with items on it still, in line with its neighbors, but perhaps not what the server has by now. The fifth slice asks the server.

### What a player could notice, and which slice sees to it

| | |
|---|---|
| A belt that leads out of the view backs up into it, one that leads in runs dry | done: the chains, `Horizon.spec` |
| Belts in view slow down as a boost from outside ends | done: by range |
| A display stands still | done: processors, over memory cells too |
| Shots off the screen can't be heard | done: turrets are live to 400 units from the view, where a shot has a tenth of its volume. Further ones are silent now |
| One that comes into view makes up for minutes at once | done: it is owed nothing |
| A belt is empty that is full on the server, or the other way round, or a wall looks damaged that was mended | the request, slice 5 |
| A flight over the whole base: how long until all is right | measured, slice 5 |
| Long frames: the power graph of 5,000 consumers | done, slice 3: `FarGraphs.spec` |
| The view drawn out over the most crowded place | slice 6 |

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
4. The live turrets, and the pass over the live ones in every other frame.
5. What comes into view is asked of the server.
6. The view drawn out over the most crowded place.

