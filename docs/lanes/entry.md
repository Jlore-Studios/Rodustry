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
| of it before the game asks its place who it is | 1553 1648 1494 | 1341 1373 1266 |
| 4 times slower | 14794 15256 15509 | 13341 13240 12569 |

Not in it: that the server's part is done beside the client's (the request goes out some 0.6 s earlier, at a quarter of the speed 2 s), and `Noise`: the tool's own stand-ins load
some 300 of the modules before its clock starts.

**What the modules cost.** To require all 626 that a client has before it plays takes 230 ms interpreted, now 135, and 25 to 35 for Luau to unpack them. After `Noise` the largest are
`Edges` 14, `Fx` 4, `Team` 3 and `data/block` 3: none is worth leaving for later. What Studio spends beyond that is its compiling of the sources, which a published place has behind it.

What the loading screen still has, at full speed: the content 280 (`ContentData.finish` 168), its pictures 250 (now fewer on a slow computer), the interface 170, sounds 53, `ContentLoader.load` and `init` 97, and before it the
543 modules 220. None of it is done twice.

## Tried, and left out

- Keeping the floors' bytes from one join for the next: 14 of 78 ms in `full-5`, 40 of 325 in sector 27. Floors are set in some eight places, and one that is missed would
  be wrong in a save for good.
- Sharing the packed rest among those of one round's start: 3 ms for each player in Hex PvP. 400 ms in sector 27, where players hardly ever come together.
- A campaign's autosave: `lane/parallel-04-saves` has it, on top of the first branch here.
- `Foresight.kinds` looks at each tile of a world for the kinds of blocks there are, 150 ms in sector 27, which `BlockIndexer.blocksPresent` knows already. It runs beside a game that
  is there, so nobody waits for it.
