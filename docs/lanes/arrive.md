# Lane: arrive

The time from the press until a player can play, and what it costs in frames: the client's scripts, the content, what a server sends as one
joins, the world on the client, the first picture. The lane owns `tools/arrive`, `FloorRenderer.dynamic` and `MinimapRenderer.later`.

The aim: do at once only what the first picture needs, and the rest beside the game.

## Measuring

```sh
MODE=hexPvp sh tools/arrive/run.sh
MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh
MODE=hexPvp FOLDER=build/before/ sh tools/arrive/run.sh    # another checkout: sh tools/before.sh first
BY=function ROWS=40 MODE=hexPvp sh tools/arrive/run.sh     # what takes it, by function. It makes all of it slower
```

It is `tools/play`'s client, interpreted as a player's computer runs it, with a clock that only runs while a script does. `join.txt` goes from the
main menu into the server's world. "Script" is ours, "on the screen" adds what Roblox takes of each frame. Old checkouts need `build/files`,
`data/upstream/sprites.json` and `src/view/SpriteData.luau` copied into them.

Two traps, both met: Lune's own file functions let a frame wait in the middle of a `require`, which looks like a stutter of 700 ms (so all the code
is read first), and a script that waits beside the game looks like a frame (so what takes less than 1 ms isn't counted as one).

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
- **The small map.** Tiles of one kind have one color: `colors` keeps it by all that `colorFor` goes by. With `MinimapRenderer.later` it is
  painted 600 tiles a frame, from the camera's row outward: sector 27's is whole after some 8 seconds, what the corner shows after one.
- **The block index.** `BlockRenderer.reload` asks each kind of block, floor and overlay once whether its tiles can be in a tree.
- **Nobody is woken as a world is made** (`Idle.making`): of 1.88 million wakes in sector 27 not one had anybody to wake. This is a server's too.

What was a mistake at first: a whole chunk of what lies ahead in one frame. A small world's frames have no slices (`Pace`), so it was 33 ms.

## What is left, by size

- The loading screen, 4 s in every scene: the planets' meshes 1500 ms, `Screen.frame` with `LoadRenderer` 660, `createBaseContent` 260,
  `EffectsDialog.setup` 220, `BaseRegistry.load` 200, `MenuRenderer` 140.
- Sector 27's world: `updateProximity` 800 ms, `BlockRenderer.reload` 1000 (three trees of 45,000 buildings: `spikes` changes them), `WorldPack.unpack` 600,
  `Pathfinder.packTiles` 450 (the `paths` lane's; a client may not need it at once), `BlockIndexer.process` 430.
- A client asks for 8 files one after another before the loading screen, 718 kB. Each is a way to the server and back.
- What a server's players wait for as a world is made or somebody joins isn't measured yet.
