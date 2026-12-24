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
3. **What leads into the view is short.** Items and liquids go from hand to hand (conveyors, bridges, routers, junctions, conduits) until they come to something whose contents the server sends. From the 369
   buildings in view of the crowded place such chains lead to 81 others, none more than 10 steps away, and from the 1,654 at the widest to 172. So a belt that leaves the view can go on to its
   true end, and nothing has to stand in for it.

## The design

On a client in a server's game only. On a server and in a world of one's own nothing changes.

**A building is either live or stands still.** One that stands still has no update, isn't asked, isn't settled, and its own time doesn't pass. What the server sends of it is still written into it, and
whoever builds, breaks, turns or configures it does so as ever. Live are:

- What is in view or within `FarBuildings.MARGIN` of it (10 tiles).
- What hands items or liquids to one of those or takes them from it, along the chain, to its first building that is no carrier, and that one too. In a player's own base a belt can be hundreds of tiles
  long, so the number of steps has a limit.
- What has an effect in view from outside: overdrive and force projectors and menders by their range, turrets by theirs.
- Processors and what they are linked to, for a display in view may be drawn by one far away. And the cores, of which there are few.

**The pass goes over the live ones only**, by a list of their places in the group that the group keeps right as buildings come and go. What it costs then goes by what is live, not by how large the base is.

**What comes into view** goes on from where it stood. What the server sends (turrets, crafters, generators, storage, drills' and pumps' neighbors that craft) is at most a round of snapshots old, six seconds. The rest
(belts, bridges, junctions, conduits) stood still since it was last live: still a belt with items on it, and in line with its neighbors, which stood still with it, but perhaps not what the
server has by now. So the client asks the server for those that come live, in one request for many, and until the answer is there they go on by themselves.

**Power.** A graph with nobody live has no update. In one with somebody live, those that stand still give and need what they did when they were last heard of: generators and crafters are sent.

**A budget.** Drawn out over the most crowded place, 306 of the updates are near. Those that are live but not in view keep the turns that they have now (`FarBuildings`).

### What it should cost

| ms here, one tick a frame | now | then, by the table |
|---|---|---|
| at the core | 18.0 | under 1.5 |
| the most crowded place | 19.0 | 3 |
| drawn out over it | 19.7 | 6 |

### What a player could notice, and which slice sees to it

| | |
|---|---|
| A belt that leads out of the view backs up into it, one that leads in runs dry | the chains, slice 2 |
| Belts in view slow down as a boost from outside ends | by range, slice 2 |
| A display stands still | processors, slice 2 |
| Sounds, fires, units that a factory or a core makes | the server makes them, or they are near: a test each, slice 2 |
| A belt is empty that is full on the server, or the other way round | the request, slice 3 |
| A flight over the whole base: how long until all is right | measured, slice 3 |
| Power bars and lasers | slice 4 |
| The view drawn out over the most crowded place | the budget, slice 5 |

## Slices

1. `lane/horizon-01-awake`: `tools/bases/awake`, the table and the design above. Nothing in the port changes.
