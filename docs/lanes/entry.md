# Lane: entry

How long it takes until one can play, and what a player who joins costs the others. It goes on from [arrive.md](arrive.md) and [network.md](network.md). Roblox runs no native
code at the moment, so every number here is interpreted (`AS=none`), in a container.

## Measuring

```sh
AS=none lune run tools/arrive/server serpulo-27          # what a server stands still for as one joins, as it saves, as a world is made. BY=function too
AS=none lune run tools/hexserver/moments full-5          # the same in a round of Hex PvP
MODE=campaign SECTOR=serpulo-27 sh tools/arrive/run.sh   # a client, from its first line of code. arrive.md says more
```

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

## Tried, and left out

- Keeping the floors' bytes from one join for the next: 14 of 78 ms in `full-5`, 40 of 325 in sector 27. Floors are set in some eight places, and one that is missed would
  be wrong in a save for good.
- Sharing the packed rest among those of one round's start: 3 ms for each player in Hex PvP. 400 ms in sector 27, where players hardly ever come together.
