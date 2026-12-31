# Lane: bases

See [LANES.md](../LANES.md). Worlds with a large base: what thousands of buildings cost a server's tick and a client's frame when
hardly any of them does anything. [bench.md](bench.md) is about ticks in general, [speed.md](speed.md) about a client's drawing.

## The target

Sector 27 of Serpulo has the largest base: 600 by 600 tiles, 44,812 buildings, 14,833 of them in `Groups.build`. In Studio, which
interprets everything and runs server and client on one PC, on 2026-12-23:

| ms in Studio | then | target |
|---|---|---|
| a server's tick | 113, of which 110 `Groups.build:update()` | 16 |
| a client's frame | 441, of which 431 `Groups.build:update()` | 8 |

### In Studio since

A server with no native code, one running world, `Idle.on` switched back and forth, 14,833 buildings and 41 units, main with #394 and #395 (before
#395 had a filter's buildings rest):

| ms a tick | with resting | without |
|---|---|---|
| six phases of 5 s in turns | 323 | 427 |
| 30 s to settle, then 10 s | 357 and 299 | 416 and 395 |

6,600 to 6,900 of the 14,833 rested. Awake: 889 bridge conduits, 870 mend projectors, 715 liquid routers, 685 unloaders, 580 bridge conveyors, 562 water
extractors, 368 force projectors, 259 phase conduits, 236 RTG generators, 229 liquid containers, 195 impulse pumps and 185 landing pads.

With #399 as it was at first, 40 s or more to settle, one side switched at a time:

| ms | with resting | without | resting |
|---|---|---|---|
| a server's tick | 169 | 252 and 260 | 8,200 to 8,400 |
| a client's frame | 235 after 60 s, 223 after 130 s | 292 | 7,700 to 7,800 |

The client had 2 to 4 frames a second, and a building was asked once in 8 updates then, so it took a minute to come to rest. What is awake costs a client twice
what it costs the server.

With #400 (637826c4): a server's tick 139 and 132 with resting, 244 and 243 without, 10,500 to 10,800 rest. A client's frame 172 and 170 after 25 s, 256 without,
10,300 rest. Main had 153 to 169 and 180 to 200 then.

With #402 (32134620), one running world, switched in turns:

| ms | with | without |
|---|---|---|
| a client's frame: `Idle`, `IdleSync` and `FarBuildings`, all on or all off | 79 and 76 | 248 and 219 |
| a client's frame: `IdleSync` and `FarBuildings` only, the rest left on | 84 and 88 | 106 and 98 |
| a server's tick: resting | 130 | 221 |

11,300 rested on the client, which had 10 frames a second and not 4. A server's block snapshots left 5,300 resting at worst without `IdleSync`, and never less than 10,000
with it.

With #404 (c85e798e): a server's tick 71 and 62 ms with 11,560 and 11,935 resting, 171 and 168 with nothing resting, and main had 98 to 102 before it. A client's update 59 ms with
11,640 resting, from 64, at 11.9 frames a second. **Its frame takes 84**: some 25 ms are outside of `Logic.update`, what draws a base of this size.

**A server that slow passes 4 ticks in an update** (`Vars.maxDeltaServer`), and that keeps more awake: what charges for 200 ticks does so in 50 updates, not
200, so whatever it is awake for in between weighs four times as much. `--length 4` measures that. It has the same kinds awake as Studio, and is the one to go by.

## Measuring

```sh
. tools/env.sh
lune run tools/bases                        # a server's ticks, interpreted, by part and by kind of building. 35 s
lune run tools/bases --by function          # where its time goes by function
lune run tools/bases --ticks 100            # the same once the base has come to rest: see "the last 20 of them"
lune run tools/bases --stir --as native --ticks 200 --timed 0   # things happen to the base; the world's hash every 10 ticks
lune run tools/bases --ticks 100 --length 4  # with 4 ticks in each update, as in Studio, where a tick takes longer than it should
lune run tools/bases --check --ticks 100    # holds each update that is passed over to what is made up for it
sh tools/bases/client.sh                    # a client's frames, the whole client of the demo place. Under 2 minutes
BY=kind sh tools/bases/client.sh            # by kind of building. FPS=60: 15 frames a second without it
```

- The client needs what `tools/play` needs: `upstream/` and `sh tools/sprites/run.sh`. The server needs `upstream/` only.
- `tools/bases/landing.luau` opens every sector, so that a campaign can begin in one. `--sector serpulo-<n>` or a preset's name
  is another. `tools/play` takes `MODE=campaign SECTOR=serpulo-27`.
- **By pulses.** A container's speed changes by a third within minutes. `tools/bases` prints a tick in pulses, a fixed work timed between the ticks,
  which holds within some 7%. 113 ms in Studio were 120 pulses here, so **the server's target is 17 pulses**. For the client compare
  yardsticks in the same way.
- **`lune run tools/bases/pair <another checkout>` says what a change gains** to 1 or 2 %, in a minute, and fails if the worlds differ ([costs.md](costs.md)).
- What makes the updates faster has to leave the world's hash as it was, with and without `--stir`.

## The baseline

The server: 116 to 124 pulses a tick, 255 to 320 ms on a container. After 40 ticks the world is `426c3063-608085`. With `--stir` it is
`f7b7e123-60ae1c` after 10, `66dcf1f0-60aada` after 40 and `a4c26de6-60fb38` after 60.

| By kind, ms here | how many | server's tick | client's frame of 4 ticks |
|---|---|---|---|
| bridge-conveyor | 1885 | 39.9 | 57.8 |
| mend-projector | 2537 | 38.4 | 149.1 |
| unloader | 943 | 29.5 | 45.5 |
| bridge-conduit | 889 | 14.8 | 21.1 |
| cyclone | 744 | 11.5 | 18.2 |
| phase-conveyor | 347 | 11.1 | 43.3 |
| water-extractor | 562 | 10.2 | 15.4 |
| tsunami | 328 | 8.3 | 15.1 |
| junction | 607 | 7.1 | 10.3 |
| liquid-router | 715 | 6.8 | 10.0 |
| spectre | 462 | 6.6 | 10.4 |
| swarmer | 390 | 5.6 | 8.9 |
| landing-pad | 185 | 5.4 | 19.7 |
| all | 14833 | 265 | 552 |

The client: 365 ms a frame with 60 frames a second, 601 with 15, on a machine a fifth slower then.

### Why a client's update costs more than the server's

**Because its frames are long.** With a frame for each tick, `Logic.update` costs a client 1.2 times what it costs the server.
With one for four ticks it is 2.2 times, and in Studio, with 2 frames a second, 4 times. What goes by the time that passed does more in
each update: four times as many mend projectors are charged in it and look for damaged blocks (59 us each, not 15), and a phase conveyor
tries to get rid of its items once for each tick (125 us, not 32). So a slow client makes itself slower. The rest is that a client's classes aren't settled
(`Rodustry.settleClasses`), and its sounds.

### What changes in a tick

After 300 ticks, of 14,833 buildings 9,000 or so have not one field that another tick would change, but for `timeScaleDuration`, which counts down for ever.
2,471 of 2,537 mend projectors only add to `charge`. The rest are mostly liquids that flow.

## What stands on the screen

Script is one half of a frame. The other is what Roblox takes to draw it, and that goes by how many sprites stand on the screen, moving or not.
`tools/bases/census.txt` counts them: by kind and layer, how many of them changed in the last seconds, how many lie under others of their own
building, and what is on the screen in the end. 1920 by 1080 at a zoom of 0.25, which is 160 by 90 tiles, 8 seconds:

| | sector 27 | `MODE=factory`, belts full |
|---|---|---|
| buildings drawn anew in each frame | 647 | 2,042 |
| sprites of buildings, and those that changed | 3,887, 1,267 | 6,045, 4,565 |
| on the screen before `Plates`: a pool's, those of kept chunks, belts | 2,435 + 876 = 3,311 | 3,251 + 321 + 1,745 = 5,317 |
| with it | 2,435 + 32, and 13 images: 2,480 | 3,251 + 59 + 1,745, and 14 images: 5,069 |

**`lane/fast-bases-01-plates`** (`roblox/client/render/Plates.luau`, `WorldView.PLATES`): a chunk of cached blocks that has stood for 3 seconds is baked
into an image by what bakes the floor, and its sprites go: a quarter of all in sector 27, a twentieth in a factory, which has few walls. Where a block of it breaks or changes, the
image goes in the same frame and the sprites are back. The images are content that can't be edited, 8 of them at most (28 MB of graphics memory), blunter where
more are seen; the canvases are the floor's. In script it costs and saves nothing that `tools/frame/pair.sh` can tell: 0.993 of the time in a flight over sector 27 (one run of 170 frames),
within the 1 or 2 % that the tool is good to. The scene `stands` of `tools/sight` holds the images to upstream's picture, in the frame right after a change too.

**`lane/fast-bases-02-belts`** (`roblox/client/render/BoardLines.luau`, `WorldView.LINES`): belts that lie in a line, up to 16, are one part once they have stood for 20 frames, which shows
as much as it needs of an image with the belt's picture 16 times in a row. The factory's 1,745 belts are 716 parts, and the whole screen 4,040 sprites. A belt that goes or turns takes its line away in the
same frame. All belts turn to their next picture some times a second, and then every part of the old one goes and every one of the new comes: 1,211 parts moved a
frame, from 2,826 (`MODE=factory sh tools/frame/pair.sh build/before tools/bases/overbelts.txt`, a camera that stands at a zoom of 0.5). With `FLIES=1`, 24 tiles a second, it
is 1,269 from 2,254, and `BoardParts.see` takes 0.37 ms a frame of our script, from 0.14 in this container. A belt that clogs joins another group of the board, so a line of a busy factory is broken every few frames.

**A zoom** out from the usual one to four times as far in half a second, and back, three times (`tools/bases/zoom.txt`, with what `tools/frame/spikes.luau` counts in Roblox's frames):

| | factory: main | with lines and images | `lane/fast-bases-03-pictures` | sector 27: main | now |
|---|---|---|---|---|---|
| parts moved a frame, on average | 654 | 432 | 430 | 319 | 197 |
| in the frame with the most | 7,815 | 7,145 | 6,629 | 3,947 | 4,011 |
| new parts in the frame with the most, and those of belts | 819, 570 | 681, 570 | 509, 366 | 224 | 228 |

The worst frame is the first zoom out, in which a factory's belts come. Each had a part for all four pictures at once. The third slice makes those that nobody sees yet in the frames after (`SOON` in `BoardParts`).
The next zooms find their parts waiting, and only move them.

**`lane/fast-bases-04-near`** (`SpriteFrame`'s option `near`, which `WorldView` sets to a tile): a sprite of an image is the part that was nearest to its place in the last picture. Items are drawn by layer, and that goes by where they are, so with
each step of one the others change places in the list, and by the list each took another's part. Roblox puts a part that goes far into its clusters anew: in Studio 1,500 small moves cost the renderer 1.3 ms, and as many of 60 studs 7 to 13.
What finds nothing near waits until all others have theirs, and then takes what is left, so one that comes is the part of one that went. Each pool keeps its slots by the tile they are in, and most stay in it from picture to picture.
`tools/bases/hops.txt` counts it, parts a picture, of 100 pictures:

| | less than half a stud | further | of those that move |
|---|---|---|---|
| `MODE=factory`, zoom 0.5, 1920 by 1080 | 814, now 1,245 | 939, now 11 | 54 in 100, now 1 |
| the same with `FLIES=1` | 703, now 1,204 | 1,107, now 16 | 61, now 1 |
| sector 27 | 189, now 221 | 87, now 11 | 32, now 5 |
| `tools/play/fight.txt` | 262, now 268 | 21, now 14 | 7, now 5 |
| `tools/play/throng.txt`, 400 units | 1,652, now 1,665 | 179, now 128 | 10, now 7 |

The parts of the board (belts) aren't in it. In script a frame over the factory takes 0.978 of the time (one run), and one of the throng 1.006 in the middle of four runs from 0.984 to 1.052, where the same code without the option had 0.947 to 1.059.

What goes far in a fight are the cells of sheets (units, effects), which this leaves as they are. By place they were found too, 19 instead of 179, but
keeping some 1,500 of them by tile took 1.07 of the frame (one run). Looking further down the list when one is somebody else's found fewer, 82 stayed, and took 1.11 in two runs, as the looks of different units take turns in a file. For the lane `units`: one that goes by whose cell it is
would need neither.

**`lane/fast-bases-05-turned`** (`PartBackend.backOf`): a picture of the belts that isn't shown lies in its place with its picture down, where it went 10,000 studs away and came back. All belts turn to their next picture several times a second. By `tools/bases/hops.txt`,
belts' parts a picture that go away or come from there: 720, now 25, and while flying 837, now 110. 709 turn over instead. What is let go of still goes away. A part of one color, a wedge and one with a gui are seen from other
sides too, so they go away as before.

**`lane/fast-bases-06-spares`** (`PartBackend.fill`, `WorldView.ready`): the parts that a zoom out takes are made before a world is shown, by the most buildings that one screen shows at the farthest zoom, 5 for one that moves items and 3 for others, up to 10,000. None goes
until the world does. By `tools/bases/makes.txt`, which zooms out as far as a player can and back, three times:

| | factory | now | sector 27 | now |
|---|---|---|---|---|
| parts made in the first zoom out, and after it | 5,643, 2,051 | 11, 40 | 3,187, 177 | 366, 81 |
| parts that come from where they wait in the worst frame | 3,789 | 1,444 | 1,140 | 1,140 |

Three things of the belts are in that too. Those that come side by side in one frame are a line at once, if its image is loaded and as sharp as the screen needs. A line takes a part that a belt by itself left. And one more layer under the belts
lifts their parts: before, all were let go of, and taken anew in each of the four pictures. What is still made in a sector are the plain shapes of lights and lasers.

**`lane/fast-bases-07-lying`** (`PartBackend.watch`, `backOf`, `rest`): what a move costs goes by whether the part gets into another cell of Roblox's, some 128 studs wide, and one that is in the camera's view costs some 3 us in each frame, whether it shows something or not. So an image that is hidden
goes to the nearest place in its cell that the camera doesn't see, with its picture down, and after 300 frames away, 40 a frame. The belts' pictures that aren't shown lie there too, not in view as in 05. By `tools/bases/cells.txt`, a picture:

| | parts moved | to another cell | in view with nothing to show |
|---|---|---|---|
| factory, 1920 by 1080, as far out as it goes | 2,661 | 57.5, now 1.1 | 1,617, now 0 |
| `tools/play/throng.txt`, 400 units | 1,832 | 38.8, now 6.2 | 0 |
| `tools/play/fight.txt` | 299 | 17.0, now 1.9 | 0 |

What still goes away are rectangles, wedges and what has a gui: they are seen from below too.

**`lane/fast-bases-08-items`** (`src/view/Rows.luau`, by `Conveyor.rows`): from far above, at less than 2.2 pixels to a unit, two or three items that lie an item's space apart on a belt are one sprite, of an image with those items in a row as upstream
draws them. Nearer, each is drawn as ever. Nothing is late: an image is made beside the frames, before a player zooms out, and until it is there the items are drawn one by one. Belts that were in view become rows over a second, and what comes into view is a row at once.
The parts that this frees take the look of the others (`lent` in `SpriteFrame`), so none is made for it: without that, 591 were made after the first zoom out, and with it 3. That is only done while no more parts
wait than the backend always keeps (`PartBackend.waits`). Else images took each other's while the camera flew, and a frame there told 5 images more, for nothing. From afar it tells 5.6 more than before, as belts become rows. `KINDS=1` has `tools/bases/cells.txt` say what each image has in view:

| factory, 1920x1080, as far out as it goes | before | now |
|---|---|---|
| parts in view | 4,554 | 3,579 |
| parts moved a picture | 2,748 | 2,333 |
| sprites on the screen (`tools/states`, `a base of 3,000 from afar`) | 1,821 | 1,268 |
| a frame of our script, four runs in turns, in yardsticks | 12.4 to 12.6 | 11.1 to 12.5 |

The script's time is within its spread, so all that is said of it is that it isn't more.

What is left on the screen, the largest first:

1. Items on belts, some 850 that lie by themselves in a factory's view, and some 600 rows of them.
2. Power lines: 3 sprites each, two of them the ends, which hardly show from far above.
3. Buildings that are drawn anew in each frame though they look the same: the bases of drills, crafters and turrets, bridges' ends. About 480 on layer 30 in sector 27
   and 280 in the factory, and 350 of turrets at rest. An image of those needs the renderer to know that they are still.

**`lane/fast-bases-11-sight`** (`TileTree.gather`, `codeOf` and `partOf` in `BlockRenderer`): what the renderer asks as the view moves. `processBlocks` makes its lists of what is in sight anew each time the camera comes to another tile or sees further, and asked every block in sight for it. What it asks changes only
with the block, but for its team and what its power is linked to, so the trees of blocks and of their lights keep the answers in their nodes until something in them comes or goes. The lists and their order are the same. The trees of floors' lights keep nothing: a tile is still in them once its floor is
another one, and its light then reaches elsewhere.

| 4,543 buildings, a frame | before | now |
|---|---|---|
| wheel: how often a block is asked what it is, and in the worst frame | 2,708 and 4,406 | 73 and 118 |
| flying 4 units a frame: the same | 6,947 and 8,496 | 66 and 122 |
| wheel: `processBlocks`, nine rounds each in three runs by turns | 2.6 to 4.6 ms | 1.1 to 2.1 ms |
| flying: the same, three rounds each | 6.5 to 9.5 ms | 2.0 to 3.6 ms |

These are frames in which it has work, on a PC that did other things meanwhile. The price: the first look at a place makes the answers, so the worst frame of a flight has 7 % more calls (`tools/states`, `flying over a base of 3,000`, 110,644 to 118,071; on average 19,525 and 19,236).

## Belts that work, on a client

**`lane/fast-bases-12-lists`** (`BeltFlow`, whose notes are in `belts.md`): a client's belts are in the server's lists too, and drawn from there.

| 2,595 belts in a factory, and 2,893 that run full | before | now |
|---|---|---|
| updates of belts a frame, usual zoom | 117 to 138, and 1,165 | 3.2, and 0.5 |
| from afar | 155 to 159, and 1,185 | 4.8, and 0.7 |
| all buildings' updates, ms a frame, usual zoom | 4.6, and 14.6 | 3.4, and 7.7 |
| from afar, two rounds | 5.1 and 5.1, and 20.0 and 21.2 | 4.2 and 4.1, and 9.7 and 9.9 |

`drawBlocks` takes as long as before. **How to clock such a thing here:** by turns within one process, 40 frames each, the middle of 200. Two processes one after the other said that drawing had become a fifth dearer, twice, and it
was only what else the PC did.

**One that stands still isn't relied on** (`lane/fast-bases-14-stands`). A belt that rests relies on the one in front of it to go on. If the view leaves that one (`Idle.lower`), nobody told the belt behind, and its next rest relied on it
again: its items ran on into those of the one that stood, it took one more in from behind, and they jumped back. Belts had this before the lists. Now `Idle.lower` tells (`BeltFlow.stood`), and `free` asks, in `BeltRest` as in `BeltFlow`.
`tests/core/world/blocks/distribution/BeltSeen.spec` holds it: random worlds of belts, each picture against a third kind, belts woken before each tick, of which nothing is worked out ahead. **To hold the lists against belts that
rest isn't enough:** both had the fault, at other times, and it looked like one of the lists.

**What a client still does with one long piece:** `Horizon.MOST` has the nearest 1,500 belts and routers of a piece live. The farthest of the others stand, fill up, and all before them back up, so belts in sight stand still too. What is above is right
by itself there, a belt behind one that stands and is full does stop: it doesn't mend that. For later.

## A calm base, and flying over one: as far as it came

Studio, with a clean clock, over 1,469 buildings in which hardly anything changes: a client's scripts take 220 ms a second, of which `show` 56, `updateBuildings` 41 and `drawBlocks` 36. In a fight over it (350 to 370) they are 57, 32
and 14. Flying over the factory: 39 to 41 frames a second at the usual zoom, 29 to 31 at scale 2.

Nothing is built, and what is told per picture hasn't been counted yet: the runs that count it never came to their turn. What reading the code says:

- What the renderer keeps today is `drawCached`: walls, menders and their like, a list for each 30 by 30 tiles, drawn anew when `recacheBuilding` says so. The bases of belts are a `Board`, which turns by itself.
- All else in sight goes through `BlockRenderer.drawBlocks` in each picture, and what it gives is compared command by command in `SpriteFrame`, whether it changed or not.
- So the next step is a cell of 8 by 8 tiles that is asked again only when something in it changed or an animation is due (10 to 15 times a second, by turns). A building that is placed, hit, set alight, unpowered or changes hands has to
  show at once. `WorldView.show` is cut into slices by the lane `units`: begin from that.
- To count: `CHANGES=1` with `tools/frame` says how much of a picture is as in the last one, by layer. What is dear is a decal's Transparency, Texture or ZIndex, 7 to 11 µs, against 1 for a part that moves.

## Buildings that rest

`src/core/entities/Idle.luau`, whose head says how it works. `Groups.build` passes over a building whose next update would change nothing, until
something wakes it. **At every tick each building is what it would be upstream**, once it is settled: a timer or a charge that goes by itself is made
up for (`catchUp`) when the building wakes, or when somebody reads it (`Idle.settled`).

To have another kind rest:

1. Write `idleFor` and `catchUp` in its class. Take all that its `updateTile` reads, and ask of each what could change it: its own modules
   (`Idle.steady`), a neighbor's (`Idle.watch`), whether one takes an item (`Idle.watchAccept`), a link (`wakeLinked`).
2. Whatever else writes to such a field calls `Idle.wake` or `Idle.changed` before it does.
3. `lune run tools/bases --check`, and again with `--stir`: nothing rests, and each update that would have been passed over is held to
   `catchUp`, field by field, to the bit. It prints how many updates it checked by kind, and what was wrong.
4. **Whatever reads a field that `catchUp` makes up for calls `Idle.settled` first**: `draw`, `drawLight`, a bar, `progress`, and a `sense` of its own, which
   answers before `BuildingComp.sense` settles it. Neither a hash nor `--check` shows one that doesn't. A spec has to ask it.
5. **Keep nothing by building in a table of a module**, not even with weak keys, if the value leads back to a building: Luau has no ephemerons, and nearly
   everything leads back by its proximity. Keep it in a field of the building. `IdleMemory.spec.luau` looks for what stays.
6. Add its world to a spec beside `tests/core/entities/Idle.spec.luau`, which also asks before anything is settled, and hold the hashes of `tools/bases`.

A filter of `Groups.build:update` is asked only for those that are awake, and not for those it has wait. On a client in a server's game that is `src/view/Turrets.luau`, by which turrets
wait for every other frame.

What rests: mend projectors while they charge, junctions, and bridges and phase conveyors, empty or blocked. Most of this base's
bridges aren't empty but full: they lead to turrets that have all the ammo they hold. So a bridge rests while nobody takes its items, and a turret that shoots
wakes it (`Idle.tell`).

A mend projector that is charged looks for damaged buildings among some thousand in its range. `BlockIndexer` keeps those that are
damaged (`notifyHurt`), and the search is only made if one is in range. **Whoever takes health from a building without `damage` has to call `notifyHurt`.**

Turrets rest without a target, while nobody they could aim at is near. `src/core/entities/Zones.luau` cuts the world into squares of 32 tiles and keeps
who is in which: units and bullets by a look once a tick, buildings and fires as they come. A turret waits at the squares that its range reaches. A
turret that heals, one that needs heat, one that a player or a processor controls and one loaded with payloads don't rest.

Unloaders rest while they have nothing to move: they wait for the items of all their neighbors, and for those that refuse.

What holds liquids rests while nothing flows: routers, containers, tanks, pumps, extractors, bridge and phase conduits. `Idle.still` says
that `dumpLiquid` would give nobody anything, `Idle.stays` the same of `moveLiquid`. Each asks whether a neighbor holds less, and whether it would refuse
(`Idle.acceptingLiquid` says which class's `acceptLiquid` can be waited for). What gives to a liquid junction waits for whoever stands behind it, also behind several, and
for what comes to stand there (`through`; `updateProximity` tells the neighbors of other teams too, as a junction gives to them). **A conduit that is asked whether it takes
a liquid doesn't sleep** (`acceptLiquid` calls `noSleep`), and one that slept and woke has another place among those that are updated. So whoever asks an empty one goes on asking.
Upstream fills some cores in every tick. An amount that is set to what it was wakes nobody (`ItemModule.set`).

A `PowerGraph` keeps what each consumer needs while it rests, and the status it gave it. `Idle.keep` has a wake forget both.

What works by itself rests between the times that it does something: generators, drills, crafters, force projectors, overdrive projectors and landing pads.
A crafter that makes or takes liquids rests only while it stands still. So do unit factories and reconstructors.
**An update that takes one `Mathf.chanceDelta` can rest too**: its chance is the second result of `idleFor`. `Groups.build` then asks for the chance in the
building's turn, so the world's random source is taken from in the same order. If it comes up, the number is put back and the building has its real update.
The first landing pad of a world that keeps the shared timers (`LandingPad.keeper`) never rests.

**A boost wakes nobody.** One that rests is settled before its time scale changes, and is asked again at its next turn (`Idle.faster`) if the scale is greater than when it was last asked, since its time runs out sooner. When
the boost ends isn't noticed: `settle` finds the pass in which it did, makes up for those before at the old scale and for the rest at 1. Only one with power has to have it end
in time (`ends`), as its graph goes by the scale (`PowerGraph.rescale`).
A rest that only a wake ends (`FOREVER`) holds at any scale, so then nobody is asked. So **`timeScale` is a field that `catchUp` makes up for**: whoever reads it settles the building first.

Bridges whose link leads to something else than a bridge rest too, and are told when that goes. One that leads to an empty tile doesn't: nobody would tell it. Behind a sorter or
a gate, another one isn't waited for if the source is one as well, as items never pass three in a row. The coolant of a turret without a target means nothing to it (`coolOnly`).

`BlockIndexer.boostable` keeps the buildings that an overdrive projector found until one of its team comes or goes.

`tests/core/entities/Zones.spec.luau` has the turrets' world, `IdleLiquids.spec.luau` the waterworks, `PowerGraphRest.spec.luau` the graph and
`IdleWorks.spec.luau` the generators, drills and projectors, `IdleBoosts.spec.luau` boosts that end in every pass that they can, and `IdleKinds.spec.luau` conduits,
junctions, dangling bridges, crafters and factories. Take a wake away, and they fail.

### On a client

**What a server's block snapshots wake.** Every six seconds a server sends all its turrets, crafters, generators and storage: here 4,241 records at once.
To read one wakes it and all that wait for it, and in one frame half of what rested was awake. `src/core/entities/IdleSync.luau` reads one that rests in quiet, compares what it
would save before and after, and wakes them only if that differs. How long a boost still lasts differs in nearly every record of a base with overdrive
domes, and is taken over without a wake.

**What is far outside the view** has an update every 8 to 30 ticks with the time that passed, `src/view/FarBuildings.luau`: that is nearly everything. **How long one waits goes by what it passes on**, so that no less
of it comes into the view: a drill for half of what an item takes it, or for `dumpTime` with a backlog, since it gives one in an update; a crafter for a craft; an unloader or a pad for 30 ticks among what the server sends,
8 beside a bridge, and not at all beside a conveyor, which takes one item at a time (behind a gate, those behind it count). What passes liquids on waits for 8 ticks, or 24 after it gave next to nothing. A pump's level stays
where it was while it gives, so it is quiet only when it is full. What passes on one item an update (conveyors, routers, junctions, bridge conveyors) and conduits never wait: with 4 ticks a turn conveyors passed a
quarter fewer items. Neither does anything on a server or in a world of one's own. `FarPaces.spec.luau` compares what comes out of a conveyor in view and far away, and the gaps in it.

Turrets that reach nothing in view wait for 8 ticks, by their own time alone. Turrets in reach wait for the frame that draws. A rule that needs both is one that may never come true.

**One that waits is passed over like one that rests** (`idle.holds`): a filter of `Groups.build:update` says with its answer for how many ticks more it will say no, and `idle.froms` keeps from when on it is owed. To ask
the filter in every frame was as dear as a fourth of the updates. When the view has moved by half of MARGIN all are asked for again (`Idle.release`).

**Power graphs** of a client have an update once in 8 ticks, `src/view/PowerGraphs.luau`.

A client is measured by `lune run tools/bases/pair build/before --client 1`, with a view of 480 by 270 at its core and everything awake at first. Whole frames, `tools/bases/client.sh`, are 5 to 10 % apart
from run to run, too much for a step of a few percent. Nearly all it updates is far: of 160,000 updates 771 were near the view, 10 of 2,900 ms.

A building is asked whether it can rest once in 8 ticks, and rests if it could twice in a row. One whose rest ended by its own clock, or by a boost
(`Idle.faster`), is asked right after its next update instead. With 4 ticks in an update that is a sixth of the time. For what a change wakes the same gained nothing.

**The first ticks of a new sector** have all of the base awake. On sector 27, a server's ticks here (interpreted, ms):

| tick | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | all ten |
|---|---|---|---|---|---|---|---|---|---|---|---|
| before | 357 | 218 | 213 | 180 | 167 | 154 | 146 | 149 | 99 | 78 | 1,761 |
| now | 238 to 255 | 209 | 237 | 204 | 190 | 112 | 79 | 75 | 68 | 59 | 1,471 |

A client that plays the sector itself, 1920 by 1080, two runs each: the longest tick 387 and 396 before, 306 and 309 now, and the first twelve 1,962 and 2,117
before, 1,781 and 1,824 now.

- Which items a turret takes was worked out for each neighbor of each. It goes by the block alone (`itemsTaken`): 80 ms of the first tick.
- In the first 11 passes a building is asked once in 4 ticks, and not at all in the very first (`Idle.NEW`, `Idle.NEWLY`). Once in 2 is less in all, but its longest tick is 351.
- **What is left can't be spread.** Each of the 14,800 has its first update in the first tick, as upstream's do, and that is 12 microseconds each. A part of them a tick later would be another world. Nor can it be
  done under the loading screen: of the 90 ms that only the first tick has, most is the bridges finding their links, which writes to what is saved, in the order of the updates. The lists of
  neighbors that could be made before are some 30 ms.
- `Pace` doesn't cut a tick of one's own world into slices. It would give up here anyway, as its frames are more than 65 ms apart.

**After the first minute** of sector 27 (`tools/bases/long --length 3 --minutes 1 --keep`, then `battle`, `late`, `without` and `pair` from what it kept), some 2,000 of the 14,833 are awake and an update of 2 ticks takes 24 to 30 ms here:

| what | of an update | what it could give |
|---|---|---|
| the walk over the buildings (`EntityGroup.updateAwake`), without what it calls | 10 in 100, the most of any function | 2.7 in 100 with a perfect list (docs/lanes/walk.md, which tried three) |
| overdrive projectors and domes, with what they boost (`without`) | 14 | most of it is the boosts, each building's own |
| bridges (`without`) | 11 | 2, by docs/lanes/works.md |
| menders (`without`) | 7 | all but the pulses themselves |

`without` is rough: some 3 in 100 from run to run.

**A pulse ends no rest** (`Idle.lapse`). A mender or an overdrive projector rested until just before its charge was full, was woken, had three to five updates of its own (it was awake early, pulsed, and had to say
twice that it can rest) and rested again. Now it does its `updateTile` in its turn, in the tick in which the charge is full, and rests on. Nothing it watches is let go, and `updateConsumption`, whose answers hold as long as nothing
wakes it, isn't asked. One whose boost ends in that tick, or that something woke, has an update as before. A class takes part with `lapse(self)`, which says how long it can rest from there.

`pair` with 100 pairs, the same hash on both sides each time (old code first, then `--swap 1`):

| ticks an update | the middle one | the mean |
|---|---|---|
| 1 | 0.970, 0.945 | 0.975, 0.946 |
| 2 | 0.969, 0.955 | 0.966, 0.953 |
| 3 | 0.969, 0.958 | 0.970, 0.963 |
| 4 | 0.951, 0.937 | 0.954, 0.935 |
| 2, a sector 200 ticks old | 0.961 | 0.960 |
| 2, this code against a copy of itself | 1.007, 1.001 | 1.009, 1.000 |

So 3 to 6 in 100, some 4.5 in the middle. `lane/works-03-projectors` had fewer updates for menders too and gained 1: it still ended each rest. `--check` holds what is made up for, not the lapses, as nothing rests in it: those are held by `IdlePulses.spec`, tick by tick
against a world in which nothing rests, and by the hashes.

**What was left after that** (same game, 2 ticks an update, 21 to 24 ms here). Nothing on the table is worth 3 in 100 any more:

| what | of an update | what it could give |
|---|---|---|
| boosts and their ends: some 400 boosts and 115 ends an update | 2.25 ms of 21.4, 10 in 100 | 0.79 ms is each building's own catching up. One whose boost ends is settled twice in one turn; settled once, 99 times an update, it took 1.005 and 0.994 (`pair`, both orders, same hash), so it was left out |
| bridges that are blocked or empty and whose arrows still run: 84 updates | 0.50 ms of 20.9, 2.4 in 100, and with the asking 3 at most | less, since a bridge that moves something every few ticks would be settled, woken and asked each time. Not built |
| asking whether one can rest: 171 times | 1.0 ms, 4.7 in 100 | 115 say no, 0.45 ms, spread over many kinds, 37 of them bridges. Asking at another time was tried before (docs/lanes/update27.md) |
| the walk, unloaders, liquids | 2.3, 1.1 and 1.1 of 24.1 ms by themselves | tried by the walk and smallserver lanes |

**The net under a forgotten wake.** `tidy` also has those it settles asked again, so each is within `Idle.NET` ticks (1,200). Who rests rightly says the same again. One whose surroundings
changed without anybody telling it would stand still for ever; so it does for 20 seconds at the most. That can hide a missing wake in play, but not from `--check`,
which has no net. It costs about 1 % (`IdleNet.spec.luau`).

**Who owes how much.** The deltas of 2,048 passes are kept (`KEPT`). `tidy` settles a few of those that rest in each pass, so that each has its turn within half of that, and no rest
needs an end.

**`idleFor` is asked at two times:** after an update (`updated` is true), and when a rest is over, without one (`Idle.more`). At the second, fields that `updateConsumption` sets, `efficiency` above all, are from the last update. If
what they go by has told of its change (a module that is watched), that is no matter, as the building was woken. The world's time tells nobody. So a factory whose time came between two updates went by the 0 of before and rested for ever.
With 1 tick an update it can't happen, and in a spec with 4 it went unseen since something else had asked before: `IdleTraffic.spec` now has each length of an update meet each remainder of the time.
`tools/parity/fuzz` makes worlds in which that kind of fault shows: `check` against `check awake`.

**A method that sets fields `catchUp` makes up for needs `Idle.changed` or `Idle.settled` before it, not after:** `pickedUp` sets a force projector's warmup to 0, and one caught up only then was warmer by a step.

**Why one has to say twice in a row that it can rest.** Its efficiency is worked out before its `updateTile`, which may then dump or use something. So a drill, a press, a kiln, a pump or a turret that was
just woken answers by an efficiency that is old already. Treated as resting after one yes, the world is another after 2 updates. One whose own clock ran out (-2) can't have that, since a change of its
modules would have woken it, so it rests after one yes. That gains a server nothing measurable (0.99 to 1.01), and a client 3 % with 4 ticks a frame.

## Done

1. `lane/bases-01-measure`: `tools/bases`, and the baseline. Nothing in the port changes.
2. `lane/bases-02-rest`: buildings that rest. A tick of the server, of the last 20 of 100: 114 pulses in one run, now 79 to 96 in four.
3. `lane/bases-03-turrets`: turrets and unloaders rest. The same tick: 68 to 73 pulses in three runs.
4. `lane/bases-04-liquids`: what holds liquids rests, a power graph keeps what those that rest need, and `dump`, `dumpLiquid` and
   `updateConsumption` ask what sorts out most first. The same tick: 53 to 56 pulses in three
   runs, and 66 to 67 without it.
5. `lane/bases-05-flow`: generators, drills, projectors and landing pads rest, and overflow gates, unloaders and `dumpLiquid` ask less. The same tick: 44 to 45
   pulses in four runs and 50 in a fifth, from 49 to 54. With updates of 4 ticks 67 to 68, from 84.
6. `lane/bases-06-client`: far buildings take turns, a block snapshot wakes only what it changes, and a client's classes are settled as a server's are. A client's frame, 180 frames from the 150th on, in
   turns with main: 295 and 309 yardsticks, now 229 and 211.
7. `lane/bases-07-kinds`: conduits, crafters, unit factories and reconstructors rest, and so does what gives through liquid junctions, has a dangling link, or waits for gates in a row. Boosts
   end no rest. An update of 4 ticks takes 0.75 to 0.76 of main's (`pair`, 41 pulses from 54), one of 1 tick 0.84 (32 from 38).
   A client's frame: 153 and 159 yardsticks, from 182 and 183.
8. `lane/bases-08-asking`: fewer questions. Rests without an end but for the net, `Idle.still` by what `near` keeps (whether items can go is `BuildingComp.dumpBlocked`'s alone), and graphs that keep a need through a boost. An update of 4 ticks
   takes 0.85 to 0.86 of main's (35 pulses from 40 to 42), one of 1 tick 0.94 (30 from 34).

9. `lane/bases-09-drawing`: turrets of a client rest wherever they stand, and the ambient sounds are looked for over several frames. `pair --client 1`: 0.81 of the time with 1 tick a
   frame, the same with 4.

10. `lane/bases-10-far`: a client's far buildings wait by what they pass on and are passed over meanwhile, and its power graphs take turns. `pair --client 1`: 0.55 of the time with 1 tick a frame, 0.78 with 4.

11. `lane/bases-11-level`: a settled base has 2,221 updates a tick instead of 2,723. One that can't rest yet when its own clock ends is asked again after its next update (`AGAIN`), and then says twice that it can. Routers whose flow is less than a float shows are level. Projectors, domes and what burns an item, all of which take one
   of an item, go by which kinds they hold (`Idle.steady(build, dry, kinds)`), so the phase fabric that unloaders pass around wakes none of them. Factories rest until their time comes, and lights rest. `pair --settle 400`: 0.93 with
   4 ticks an update, 0.92 with 1. `pair` alone measures the first 100 ticks after a landing, in which much hasn't come to rest: 0.97.

**Tried and left out:** bits for who is awake, so that a pass needn't walk over all 14,833 places: the walk is 0.5 ms of 60 to 80 in this container, and bits would save 0.35. `FarBuildings.WORK` and `QUIET` twice as long: 0.92 of a
client's time with 4 ticks a frame, 0.91 with 1, but liquids far away then stand for up to 48 ticks at each router. That is for somebody to look at in Studio first. `PowerGraphs.SPAN` 16: 0.98. A landing pad that holds items has nothing to do with the water that is pumped into it, but its `efficiency` goes by that, and a processor may read it. Bridges that give less than a float shows: there
are none on sector 27. To ask one that keeps saying no half as often, then a quarter: more stays awake, 0.99 to 1.02 with 4 ticks and 1.05 to 1.24 with 1. To wake who
waits for a neighbor's liquid only once that holds less than the building does, instead of at every change: some 250 routers and containers could rest that change nothing, and an update takes 1.01 to 1.05.

A base comes to rest slowly, as its liquids level out: 5,400 of its buildings are updated after 150 ticks, 4,800 after 375 and 4,300 after 900, and a
tick takes 0.68 of what it does after 150.

## Next

No large gain is left in what rests (server) or waits (client). What remains here is what a measurement in Studio brings up.

What an update costs of those that are awake is the lane `costs`' now: `src/core/world/blocks` and the building's own components. This one keeps `Idle`, `Zones`,
`EntityGroup`, `src/view/FarBuildings.luau` and the kinds that rest.

1. The far ones that are awake on a client, nearly all of its time. Outside of `Logic.update` a frame has little that goes by the size of the base: the ambient sounds did (`AudioThread.doLoop`, 805 sources
   most of which are out of earshot, once in 50 ms, which is every frame of a slow client), 7 of some 21 ms in this container. The rest is the renderer (5), `Screen.frame` (4) and the interface (2), which are the same in a small world.
2. Of the 2,221 updates of a settled base some 450 change nothing: unloaders between two items (78), landing pads (42), routers and tanks that are being filled, turrets with an enemy's building in range that they can't hit,
   which look for a target once in 20 ticks (some 50). None of these is more than 2 % of a tick. All others move something.

**A player's own base** (`lune run bench serpulo` and `hex`) is another thing: of 2,200 conveyor updates in a tick only 144 change nothing in the one and none in the other, since full conveyors that lead to a
core move their items all the time. Rest gains little there. It is what an update costs that counts, so that is the lane `costs`'.
