# Lane: entry

How long it takes until one can play, and what a player who joins costs the others. It goes on from [arrive.md](arrive.md) and [network.md](network.md). Roblox runs no native
code at the moment, so every number here is interpreted (`AS=none`), in a container.

## Measuring

```sh
AS=none lune run tools/arrive/server serpulo-27          # what a server stands still for as one joins, as it saves, as a world is made. BY=function too
AS=none lune run tools/hexserver/moments full-5          # the same in a round of Hex PvP
MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh   # a client, from its first line of code. arrive.md says more
STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt   # a place that goes straight into its world
```

The client's clock stands while its server answers. So what goes on in both at once isn't in the client's numbers: a world that is asked for earlier.

`WorldView.show`'s time in the step "until the player is there" is mostly `PngReader`, which stands for Roblox's own reading of images: it isn't ours.

## The whole way

From the client's first line until the player is there, in a place that goes straight into its world. Milliseconds on the screen, `main` as this lane began → with all four parts, one run each
(the parts' own tables have three in turns). The server's answers aren't in it.

| | groundZero | Hex PvP | sector 27 |
|---|---|---|---|
| the scripts begin | 234 → 148 | 236 → 167 | 220 → 177 |
| the loading screen | 1134 → 878 | 1175 → 1025 | 1167 → 1022 |
| the game comes up | 82 → 89 | 85 → 106 | 88 → 90 |
| the world is read | 589 → 476 | 806 → 639 | 7334 → 5600 |
| the player is there | 1736 → 1510 | 1506 → 1295 | 2308 → 2098 |
| **all of it** | **3775 → 3101** | **3808 → 3232** | **11117 → 8987** |

And on a computer 4 times slower:

| | groundZero | Hex PvP | sector 27 |
|---|---|---|---|
| the scripts begin | 940 → 659 | 861 → 672 | 855 → 680 |
| the loading screen | 5292 → 3993 | 4872 → 3965 | 4637 → 4040 |
| the game comes up | 308 → 320 | 292 → 268 | 320 → 314 |
| the world is read | 1670 → 1517 | 2280 → 2357 | 29454 → 21048 |
| the player is there | 5821 → 5327 | 5254 → 4995 | 9841 → 7194 |
| **all of it** | **14031 → 11816** | **13559 → 12257** | **45107 → 33276** |

- "The player is there" is mostly `PngReader` again. Its longest frame is longer at full speed, 281–303 → 412–484 ms: more of it falls into one frame. The black picture is still up then.
- The first second of play is as it was in groundZero and Hex PvP. In sector 27 its longest frame was 16 ms and is 21 at full speed, and 69 and 67 on the slow one.

## Done

### 1. A join is written at once and packed beside the game (`lane/entry-01-join`)

Of what a join stopped the server for, a third was writing the world, and that has to be one moment of the game. The rest was `WorldPack.pack`, which only takes
bytes. So `Connection.sendWorld` writes, and leaves the packing to `src/net/WorldJobs`: a queue of threads that pause where `Threads.rest()` is called.
`world:packets(id, enough)` goes on with it until `enough()` says that this update has had its time. Until the world is packed, the list ends before it, and
what comes after it in the game comes after it in the list. `packets(id)` without `enough` packs all of it, as specs and other hosts count on.
`roblox/server/Game` gives an update what its step left of a tick, a quarter of what the step took, or 8 ms, whichever is most, and 250 ms as long as nobody plays.

And the writing itself takes less: `BuildingComp.writeAllTo` writes a building into the stream's buffer, where each used to go through a buffer of its own, and
`SaveVersion.writeMap` keeps the buffer in its loops. A save has that too.

In turns with `origin/main`, three runs of three joins each, in ms:

| | the server stops for, before | after | packed beside the game |
|---|---:|---:|---:|
| `full-5` (Hex PvP, 30 players) | 192–217 | 58–78 | 94–120 |
| sector 27 | 975–1410 | 244–321 | 505–860 |

- The clients get the same bytes, and the worlds' hashes are the same.
- With 8 ms an update, `full-5` takes 9 to 15 updates and sector 27 some 60 to 90, of 14 ms at most. So one who joins sector 27 waits 1.0 to 1.5 s longer, and those
  who play don't stand still for a second.
- To hold the 14 ms, `Zlib.adler32` rests too: at the end of sector 27's 1.4 MB it took 20 ms more in one go.

What a stop still has in `full-5` (70 ms): `writeMap` 58, of it the floors 14 and the empty tiles 12, the rules' JSON 6, the teams' blocks 2.4.

### 2. A client's world has what its camera sees (`lane/entry-02-load`)

Of the seconds that sector 27's world takes on a client, 4.3 were `World.endMapLoad`. Four changes:

- **A building is told of its neighbors once** (`src/core/entities/Neighbors`, a server's too). Upstream tells a building and all around it again at each of its tiles: 94,911 times
  more for 44,812 buildings. Most methods do the same again: `Neighbors.again` lists those for which another call changes nothing, `Neighbors.own` those that a building needs only
  at its own turn, as it asks for everything around it then. They are known by the function itself, so a class with its own method is asked again until somebody has
  looked at it. Cores, stack and payload conveyors, doors and the logic displays are left as they are: with three cores whose items differ, the second call matters.
  `LoadProximity.spec` holds every field of every building to upstream's way, in eight crowded worlds.
- **A client packs no ways**: `Pathfinder.packTiles` was 450 ms, and `updateTile` and `run` do nothing there. `Pathfinder.get`, which `isPathImpassable` asks, packs a tile
  at the first question.
- **The renderer's trees get what is near the camera** (`BlockRenderer.later`, `src/core/graphics/Waiting`, which the client sets). A world waits in squares of 8 by 8 tiles. The
  camera's bounds, and a chunk that is cached, fetch those that can reach into them, and one a frame comes ahead. What reaches further than 16 tiles is in the trees at once.
  Within a layer the order is another, so `Renderers.spec`, which holds frames to Java's, runs without it, and `BlocksLater.spec` compares both ways over 400 frames of a camera
  that walks and jumps while blocks and floors change.
- **The block index** goes through `process()` for a building's own tile only: 45,244 calls for 139,764.

In turns with `origin/main`, three runs each, ms of script:

| sector 27 | before | after |
|---|---|---|
| asking for the world | 6686 6658 6202 | 4641 5529 4687 |
| of it `World.endMapLoad` | 4282 4320 3856 | 2289 2607 2310 |
| of it `BlockRenderer.reload` | 1168 1146 1108 | 444 457 454 |
| all of it, from the first line | 11433 11269 10883 | 9302 10626 9362 |
| Hex PvP: asking for the world | 513 501 462 | 443 441 466 |

A server's landing in sector 27 takes 4.5 to 5.1 s for 5.2 to 5.6. The first seconds' longest frames are as they were. groundZero gains nothing: its world is small.

What is left is flat: 45,000 buildings at 25 µs to make, 8 to read and 13 for their neighbors, 600 ms for `WorldPack.unpack`.

### 3. Who goes straight into a world asks for it before the game is up (`lane/entry-03-start`)

A place for one mode or one sector (`straight`) takes its player into the world without a menu. Until now it loaded all of the game, showed the menu under a black picture for a few
frames, and asked for the world then. Five changes, of which the last two are for every client:

- **It asks once its content is there** (`Launcher`, `Place.ahead`, `HostNet.ahead`), while the interface is still being made. The server asks its place who this is, loads what it has of them,
  and writes and packs the world in that time. What comes before the client connects waits in `HostNet`'s `early`. It has to come after `Vars.content:init()`: a client says which
  names of the content it has (`WorldPack.id`), and the init adds one more. And it ends its frame: Roblox sends a message at a frame's end, and the interface takes the next.
  A player without a name isn't taken in, and asks as before.
- **The menu's world isn't made** while the picture over it is black (`MenuFragment.black`). A player who comes to the menu later gets it then.
- **Loading goes on for four times as long as its picture took.** A picture of the loading screen takes 0.2 s on a computer four times slower, and one was due each 0.1 s: a third of the
  loading was pictures.
- **The game's texts are read by lines** (`PropertiesUtils.load`), and only those with an escape other than `\n` char by char: 100 → 36 ms. The spec has Java's answers for 1500 texts, and
  reads the whole of `bundle.properties` both ways.
- **`Noise` makes its tables at the first noise**, as Java's class does at its first use, and not as its module loads: 95 ms, on servers too.

groundZero, from the client's first line until the player is there, in turns, three runs each, ms on the screen:

| | before | after |
|---|---|---|
| at full speed | 3954 4027 3882 | 3504 3535 3165 |
| of it until the game is up | 1553 1648 1494 | 1341 1373 1266 |
| 4 times slower | 14794 15256 15509 | 13341 13240 12569 |

Not in it: that the server's part is done beside the client's (the request goes out some 0.6 s earlier, at a quarter of the speed 2 s), and `Noise`: the tool's own stand-ins load
some 300 of the modules before its clock starts.

In Studio, where the server and the client share a core, it is within what runs differ by: in turns old, new, new, old, 3.76 and 5.07 s on `main`, 4.19 and 4.13 s with this, from the
client's code being there to playing. So the gain above is counted, and not seen there.

**What the modules cost.** To require all 626 that a client has before it plays takes 230 ms interpreted, now 135, and 25 to 35 for Luau to unpack them. After `Noise` the largest are
`Edges` 14, `Fx` 4, `Team` 3 and `data/block` 3: none is worth leaving for later. What Studio spends beyond that is its compiling of the sources, which a published place has behind it.

What the loading screen still has, at full speed: the content 280 (`ContentData.finish` 168), its pictures 250 (now fewer on a slow computer), the interface 170, sounds 53, `ContentLoader.load` and `init` 97, and before it the
543 modules 220. None of it is done twice.

### 4. The map's bytes are kept from one join for the next (`lane/entry-04-cells`)

Writing the world is the part of a join that has to be one moment of the game, and most of it is `SaveVersion.writeMap`: 290 ms in sector 27, of which 120 to 140 are what the buildings
hold. The rest says which floor, overlay and block each tile has, and that hardly changes.

`src/core/io/MapBytes` keeps it, from the first time that a world is written for a player. `writeMap` goes over the map from run to run, and looks at nothing but the tile where it is,
those of its run and the one behind it. So the map is kept in sections of 1,024 tiles: a section says the same for as long as it begins with the same tile and none that it looked at has
changed. A run is 256 tiles at most, so whoever changes a tile makes its own section stale, and the one before if the tile is among the first 256. When the world is written, stale
sections are made again, and so is the next one if it begins elsewhere now. What buildings hold, and a tile's own data (`saveData`), is never kept: it is written into its place each time.

- Who says that a tile changed: `Tile`'s setters (there is no other place outside of the editor that sets a floor, an overlay, a block or a building) and `Tiles.set`. `World.beginMapLoad`
  and a data patch drop all of it, and nothing is kept while a map is made or in the editor. It hangs on the world's `Tiles`, so it goes with them.
- `MapBytes.spec` compares it with `writeMap` without it, to the byte, after each kind of change and after 150 turns of random ones around the sections' edges. With any one of the notices
  taken away it fails, but for the one for a big building's other tiles as it is placed: upstream clears those first, which says it already.
- The modules of a building write into the stream's buffer too (`ItemModule.writeTo` and its like, held to `write` by `Joining.spec`): 45,000 buildings take 125 ms for 142.
- A save of a world that somebody joined has all this too.

In turns with the branch before it, three runs each, ms that a join stops the server for:

| | before | after |
|---|---|---|
| sector 27, the first to join | 283 304 290 | 273 278 241 |
| sector 27, the ones after | 269–344, mean 302 | 143–189, mean 176 |
| sector 27, 20 s after the last one | 380 378 | 257 214 |
| `full-5` (Hex PvP, 30 players) | 64–72, mean 69 | 34–46, mean 39 |
| `full-5`, 20 s after the last one | – | 60 49 |

Those 20 s make 2 to 15 of `full-5`'s 104 sections stale. In sector 27 it is the buildings that rest: they are brought up to now as they are written, 56 ms after 10 ticks and 106
after 10 s, a fifth of it the bridges.

**What is left can't be put off.** Of the 176 ms, 125 are the buildings' own, up to 50 more are those that rest (`Idle.settled`), 10 are the rules' JSON. What a building
holds changes with every tick, by hundreds of places in the code, and nobody says so: health, items, progress, efficiency. A map written over several ticks would need each of them to tell,
in the hottest code there is, or it would have a drill of one tick beside a belt of another, an item in both or in neither. So there is no safe way to split it.

The packing beside the game takes a quarter of an update on a server that is over its tick already (`Game.PACK_SHARE`). It stays: with less, one who joins sector 27 waits longer by as
much as the others gain, and it is over after two seconds.

## Tried, and left out

- Sharing the packed rest among those of one round's start: 3 ms for each player in Hex PvP. 400 ms in sector 27, where players hardly ever come together.
- A campaign's autosave: `lane/parallel-04-saves` has it, on top of the first branch here.
- `Foresight.kinds` looks at each tile of a world for the kinds of blocks there are, 150 ms in sector 27, which `BlockIndexer.blocksPresent` knows already. It runs beside a game that
  is there, so nobody waits for it.

## Where it stands

All four parts are in pull requests: #640, #647 and #651 are merged, #653 is the fourth and the last that this lane was given. What is left, by size:

- `WorldPack.unpack` 600 ms and making 45,000 buildings 1.1 s on a client of sector 27. Both are flat: no single piece of them is large.
- What resting buildings owe as a world is written (`Idle.settled`), up to 106 ms in sector 27. They could be brought up to now over the updates before a join, once a player is
  known to be coming. Not tried: a call that owes only ten ticks still costs half of that.
- The loading screen: the content 280 ms, the interface 170.
