# Lane: arrive

The time from the press until a player can play, and what it costs in frames: the client's scripts, the content, what a server sends as one
joins, the world on the client, the first picture. The lane owns `tools/arrive`, `FloorRenderer.dynamic`, and the switches `later` of
`MinimapRenderer`, `Planet` and `EffectsDialog`, which only the demo's client sets.

The aim: do at once only what the first picture needs, and the rest beside the game.

## Measuring

```sh
MODE=hexPvp sh tools/arrive/run.sh
MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh
MODE=hexPvp FOLDER=build/before/ sh tools/arrive/run.sh    # another checkout: sh tools/before.sh first
MODE=campaign STRAIGHT=1 SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/start.txt    # a place that begins in its game
SPEED=0.333 MODE=hexPvp sh tools/arrive/run.sh             # a computer three times as slow
lune run tools/arrive/server serpulo-27 [--from build/before]    # what a server stands still for. BY=function too
BY=function ROWS=40 MODE=hexPvp sh tools/arrive/run.sh     # what takes it, by function. It makes all of it slower
```

It is `tools/play`'s client, interpreted as a player's computer runs it, with a clock that only runs while a script does. `join.txt` goes from the
main menu into the server's world. "Script" is ours, "on the screen" adds what Roblox takes of each frame. Old checkouts need `build/files`,
`data/upstream/sprites.json` and `src/view/SpriteData.luau` copied into them.

Two traps, both met: Lune's own file functions let a frame wait in the middle of a `require`, which looks like a stutter of 700 ms (so all the code
is read first), and a script that waits beside the game looks like a frame (so what takes less than 1 ms isn't counted as one).

Sectors: `serpulo-170` is groundZero, the first level. `serpulo-15` is made by the generator, 432 by 432. `serpulo-27` has the largest base.

"The menu comes up" ends as nothing is made beside it any more, so its time on the screen is no wait: a player can press from its first frame on.

## What it takes

A container, ms of script, three runs each in turns (before and after `lane/arrive-01-world`):

| | hex PvP, before | after | sector 27, before | after |
|---|---|---|---|---|
| the scripts begin | 673 491 433 | 589 502 481 | 611 443 468 | 442 489 544 |
| the loading screen | 4057 5375 4113 | 4285 3977 4382 | 3972 3720 4569 | 3780 4435 3911 |
| **the world** | **3294 2522 2006** | **615 714 547** | **13772 11858 15107** | **8759 7954 8910** |
| until the player is there | 117 109 111 | 133 132 153 | 318 315 279 | 292 311 378 |
| the first second, its longest frame | 7 8 7 | 10 8 10 | 20 14 16 | 19 23 18 |

## The world: 01

- **The floor.** `FloorRenderer.dynamic` is upstream's own switch, there a constant. `reload` draws the chunks in view, since `Control` has put the
  camera at the core by then. After that `cacheAhead`, once a frame, has a chunk in view at once, and one just outside a few columns of tiles
  a frame (`COLUMNS`). A chunk is in its place only when it is whole. A change to one that is half drawn marks it, and it is drawn anew. A far chunk is
  never drawn, which saves its memory too. `Lod.disable` (a picture of the whole map) and the map editor get everything at once.
- **The small map.** Tiles of one kind have one color: `painter` keeps it by all that `colorFor` goes by, and goes over a row in one flat loop. With `MinimapRenderer.later` it is
  painted 600 tiles a frame, from the camera's row outward: sector 27's is whole after some 8 seconds, what the corner shows after one.
  On 2026-12-26, sector 27 right after a landing, 30 frames a second, interpreted, `tools/frame/pair`, three runs: that loop has `MinimapRenderer.update` take 1.3 to 1.6 ms a frame for 2.4, 7 to 8 in 100
  of the frame, for the ten seconds that it takes. `tests/core/graphics/MinimapRows.spec` holds it to each tile's own color. **Tried and left out**: rows that nobody sees yet at a quarter of the pace. From the third second to the tenth
  a frame takes 9 in 100 less still, and for half a minute after that 3 to 5 in 100 more, since the work is the same.
- **The block index.** `BlockRenderer.reload` asks each kind of block, floor and overlay once whether its tiles can be in a tree.
- **Nobody is woken as a world is made** (`Idle.making`): of 1.88 million wakes in sector 27 not one had anybody to wake. This is a server's too.

What was a mistake at first: a whole chunk of what lies ahead in one frame. A small world's frames have no slices (`Pace`), so it was 33 ms.

## The loading screen: 02

ms of script, three runs in turns, `main` and after both branches. On the screen, a frame of Roblox's for each of ours:

| | before | after |
|---|---|---|
| the loading screen (Hex PvP) | 4308 5106 3548 | 1113 1070 1322 |
| straight into groundZero, all of it, on the screen | 7202 7109 6652 | 2994 2868 2792 |
| straight into sector 15, the same | 10283 10631 10190 | 4504 4889 4903 |
| three times slower: the loading screen, on the screen | 17841 | 4456 |
| three times slower: Hex PvP's world, the same | 7421 | 2062 |
| three times slower: the longest frame of the first second, groundZero and Hex PvP | 14 19 | 16 20 |

- **A planet's glow** (`SerpuloPlanetGenerator.glows`): each of a mesh's 7,292 colors asked all sectors whether they have a base, 2.2 million calls. They are found
  once for a mesh.
- **`Planet.later`**: a planet with sectors has its meshes made by `loadMeshes`, when it is first drawn or beside the menu (`Launcher`'s `planets`),
  and in a campaign ten seconds after a world has come. `reloadMesh` meanwhile marks one that is half made, which is then made again.
  `PlanetGrid` rests as it makes a grid.
- **`EffectsDialog.later`**: the list is made when it is shown. It draws 60 effects 240 times each to find their sizes.
- **The enemies' base parts** (210 files) are read when somebody asks `Vars.bases` for something, which in another server's game nobody does.
- **The maps' pictures** come one after another while the menu is there, and only then. Each is a PNG of some 13 ms.
- **The files** that every start reads are asked for at once (`Files.ahead`), where eight went to the server and back one after another. No tool here
  shows what that saves: it is eight times a player's ping, less one.
- **A sector's darkness** (`World.sectorEdge`): the polygon's sides are worked out once, and the noise only where it can bring a tile outside.
  A client, a server and the generator all ask it. `updateDarkness` of sector 15: 1295 1270 1295 ms before, 541 557 829 after.
- The loading screen draws 10 times a second and not 20: a picture of it takes 40 ms. Its panels wait for a font, and by then the rest can
  be done within one frame. So the first frame with the font shows them and does hardly more (`tests/roblox/Demo` wants to see it).

Two mistakes that only a slow computer showed (`SPEED`): the maps' pictures went on in a game that somebody had joined at once, and groundZero's
small map, most of which lies far outside of its limits, asked each tile for its color. The longest frame of the first second was 72 ms.

## A server

`tools/arrive/server`, ms in a container with other work beside it:

| | groundZero | Tower Defense | Hex PvP | sector 27 |
|---|---|---|---|---|
| a player comes | 23 | 11 | 26 | 460 to 680 |
| the world is saved | 33 | 15 | 62 | 580 |
| a save is loaded | 139 | 39 | 236 | 4470 |
| another world is made | 307 | 28 | 564 | 4680 |

- While a world is made nobody plays. Rounds of Hex PvP are the lane `hexserver`'s.
- **Not worth it:** a join, and a campaign's save every two minutes, stop the server for half a second in the largest base, and for one or two ticks
  anywhere else. The profile of a join: `SaveVersion.writeMap` 610 of 830 (44,812 buildings at 8 µs), `WorldPack.pack` 200. A short way for buildings without
  modules might take a quarter off (an estimate, not built), which is a stutter still, and the world has to be of one tick, so it can't be
  written in slices.
- The first client that asks has the server read all of the folders' files: 70 ms, once, before anybody plays.

## In Studio, and why the lane ends here

The coordinator's times for sector 27, two runs each in turns, before and after 01 and 02, client and server on one PC:

| | before | after |
|---|---|---|
| the client's first line to the world being played, s | 39.7 30.3 | 26.4 21.8 |
| the menu's loading, s | 5.8 4.6 | 3.1 2.1 |
| the server's message to the world, s | 18.2 13.4 | 9.0 8.5 |
| the longest frame of the first second, ms | 173 123 | 118 94 |

7 s of each are the server's four tries at a data store that an unpublished place has not.

**Could half of the 8.5 s go? No, a third at most.** It is neither the unpacking (600 of some 6,200 ms here) nor the server's packing (some 500 ms for a join), but the
buildings. With whole parts taken out of the code, which no real change could do for nothing, `asking for the world` in ms, one run each and two of the first:

| | |
|---|---|
| as it is | 6407 6089 |
| no trees of what to draw (`BlockRenderer.recordIndex`) | 5700 |
| and no `Pathfinder.packTiles` | 5862 |
| and no `BuildingComp.repeatProximity` | 4146 |

So the trees and the ways would give a tenth together if they were made beside the game. The one part worth a look by whoever has a slice for it is `repeatProximity`, some 1,500 ms and
a server's load too: a building of several tiles tells itself and its neighbors again at each of its tiles (95,000 times), as upstream does. To leave that out it would have to be
shown for each `onProximityAdded` and `onProximityUpdate` that the second time changes nothing, the order of power graphs and of sums of floats among it.

**`tools/memory/heap` gives up in a process with a large heap** ("the collector doesn't get to the end"), and every spec after it then finds its world still open.
`main` at ec0404d99 fails 31 that way in `lune run tests/run core/entities/ core/core/NetClient core/world/ Headers Purity Memory`, from `AimRest` on, and passes each of them alone.

## What is left, by size

- The loading screen: `createBaseContent` 260, `MenuRenderer` 140 (its `generate` resizes `Vars.world`, so it can't be made beside a world that loads), `Maps.load` 230
  (a world's save asks for the maps by name).
- Sector 27's world: `updateProximity` 800 ms, `BlockRenderer.reload` 1000 (three trees of 45,000 buildings: `spikes` changes them), `WorldPack.unpack` 600,
  `Pathfinder.packTiles` 450 (the `paths` lane's; a client may not need it at once), `BlockIndexer.process` 430.
- Sector 15's: `updateDarkness` 540, `World.addDarkness` 180 to 280.
