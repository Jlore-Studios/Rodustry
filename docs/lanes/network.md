# Lane: network

See [LANES.md](../LANES.md). What goes over the wire, and how long a player waits. [server.md](server.md) has the remotes, `src/net` the
formats, and [API.md](../API.md), "Clients", what a host has to do with the packets.

## The limits

Roblox lets a server send a client some 50 KB a second before it queues, and drops unreliable events that wait. An unreliable event takes
some 1,000 bytes with what Roblox adds, so a bundle has 960 at most (`roblox/shared/Frames`). A phone's connection is worse.

## Measuring

```sh
. tools/env.sh
lune run tools/wire base                        # bytes a second to a client by kind of packet, and what a player who joins is sent
lune run tools/wire sector --as native          # the same with everything native: less time, where only the bytes count
lune run tools/wire fight --entities 1          # what the entity snapshots are of
lune run tools/wire hex --delay 12 --loss 5     # 200 ms each way, and 5 % of the unreliable events lost
lune run tools/wire hex --from build/before     # another checkout's (sh tools/before.sh makes one)
lune run tools/wire/pair build/before sector    # what writing the world on joining takes, here and there in turn, to the same bytes
lune run tools/wire units600 --as native        # a crowd, a menu's world, a watcher, a tower defense wave: see wire.md
sh tools/frame/enter.sh build/before            # what a player waits for from entering a place to the first frame of its world
```

The worlds are `tools/wire/worlds.luau`'s: `base` (2 players, one base, 22 units), `sector` (sector 27 of Serpulo, 14,833 buildings that are
updated, 2 players), `fight` (the bench's `serpulo`: 16 bases, 316 units, 4 players) and `hex` (the bench's round with 8 players). Twelve seconds hold two
of upstream's rounds of block snapshots. **The bytes and the hash are the same in every run**, so one is enough. The milliseconds are not: take three in turn.

`tools/place` measures the whole demo place with a crowd, and `tools/play` with FRAME=1 a whole client.

## The baseline

Main as of cb439ac2, bytes a second to one client, with what `Frames` puts around each packet, from `--seconds 12 --settle 3`:

| | base | sector 27 | fight | Hex PvP, 8 |
|---|---|---|---|---|
| all | 2,420 | 41,600 | 35,300 | 10,840 |
| the most in one second | 4,470 | 221,900 | 70,700 | 22,100 |
| entity snapshots | 1,690 | 4,790 | 27,600 | 6,620 |
| block snapshots | 370 | 36,000 | 6,570 | 1,740 |
| state snapshots | 310 | 715 | 535 | 1,510 |
| the world on joining, bytes | 8,300 | 376,000 | 73,400 | 43,200 |
| the same before it is deflated | 35,000 | 2,490,000 | 465,000 | 215,000 |
| ms to write it, to deflate it, to inflate it | 14, 4, 3 | 447, 299, 104 | 104, 72, 20 | 45, 49, 12 |

- **The block snapshots came all at once**, every six seconds: 195 KB in one tick in sector 27. Most of that would be lost.
- A world is nearly all `writeMap`. Of a small one's 8 KB, 4 are the content header, which is the same for everyone.

## How it works

`src/net/EntityDeltas` has the format, `src/api/Connections` what is written when, and `Api.packetReader` the client's end. For a client that joined with
`deltas`, all three kinds of snapshot are what differs from what it has said that it got, and it puts together upstream's packets of them, to the byte. So
`NetClient` handles what it always did, and a building that is as it was is still put right by each snapshot: the client plays it on by itself meanwhile.

**Buildings.** Upstream writes and sends all synced buildings in one tick, every six seconds. `Provider.beginBlocks` notes their positions then (never the
buildings: they would hold their world), and `writeBlocks` writes a part of them with each entity snapshot, so that all are through when the next round
begins. Each is what it is when it is written. A client who has just joined knows none, and gets some 2,000 bytes of whole ones
with each snapshot (`MOST_WHOLE`), so in sector 27 it takes some 25 seconds until all have been sent once: the world it was sent has them already. A client without deltas gets what
upstream sends.

**Units.** One that is further from the client's view than its range and twenty tiles (`EntityDeltas.isFar`) goes with every fifth
snapshot, a fifth of them with each. It goes at once if the client doesn't know it, or when the view comes near. The player's own always goes. The client's
interpolation takes the time between two snapshots of a unit as it comes, so a far one glides on, a second late. Upstream's packets of
one snapshot, 800 bytes each, are gathered into one source (`Provider.gather`), so that they fill the packets that go out.

**Digits.** Within a snapshot for clients who all have deltas, `EntityIO.short` rounds where a unit is and aims to 1/16 of a world unit, its angles to 1/64 of a
degree, and its speed to 1/128. Only `writeSync` does, never the entity itself or a save. As soon as a client without deltas is served, all get upstream's numbers.

**The world on joining.** `Connection.sendWorld` has `NetworkIO.writeWorld` write it as ever, and `src/net/WorldPack` makes half as many bytes of it as zlib does. The
client's `Api.packetReader` makes upstream's stream of that again, to the byte, so `NetworkIO` reads what it always did, and a save has nothing to do with it.
- The floors, the ores and the blocks are three grids, which `src/net/GridCoder` codes as image formats do: each tile by what is around it, a building as one square.
- What the buildings write of themselves is put together by block and length, and goes column by column. A link (a bridge's, a node's) goes as how far off its other end is.
- The names of all content, by which a client tells the server's ids, take 4 KB. A client says in `enter` what stands for its own (`WorldPack.id`), and isn't sent them if they are the same.
- A world that isn't as `writeMap` writes it goes as upstream sends it, and so it does to a client without deltas.

**Writing it** stops the game for everybody. What makes it bearable:
- A number goes straight into the buffer of a `ByteArrayOutputStream` (`DataOutputStream`'s `take`, `ByteArrayOutputStream.room`), and `SaveVersion.writeMap` has
  every building write into one such stream of its own, a chunk's length being filled in once it is known. This is for saves too, whose bytes stay as they are.
- `WorldPack.pack` keeps the three grids that it coded last, and what became of them (`Kept`, one for each `Provider`). The next player's often are the same: all three as a
  round begins, and the ground at any time. Each is compared cell by cell, with its width and how large its blocks are, so nothing has to say that the world changed.

To write a building settles it (`Idle.settled`), which changes nothing in the world: the hashes of `tools/wire` are what they were.

**Entering a place.** What a start asks the server for is what the first screens show (`Asking`, all at once and from the first line on: `Files.ahead`). Upstream's maps and their pictures aren't among it: they are
two thirds of what it was, and only a player's own games and the campaign's screens need them. `roblox/client/Later` has them come after:
- They are asked for once the menu has been seen for `Later.SOON` frames, one folder after the other, and only if the menu has an entry that leads to them. A player in the server's world is sent none of it.
  The parts of the enemies' bases follow, which the game reads in the middle of a frame.
- Whoever needs them before that waits: a screen (`hold`) behind the loading screen, whose button gives up, and a method of `Maps` that reads the list (`Later.OF_MAPS`).
  A list of maps waits for the pictures too, since it keeps those that it was made with.
  **A new method of `Maps` that reads `self.maps` belongs in `OF_MAPS`**, and `Later.spec` says so.
- If the server doesn't answer, the menu asks no more by itself. The next one who needs them asks again, and is told if that fails.

What else a start leaves for later (the planets, the list of effects, the enemies' parts) is the lane `arrive`'s ([arrive.md](arrive.md)).

`SettingsMenuDialog.once`, a host's to set, has the settings make their pages once, with a rest after each setting. Upstream makes them again with each setting that is added.

## Done

1. `lane/network-01-measure`: `tools/wire`, and the baseline.
2. `lane/network-02-blocks`: the above. Bytes a second to one client, before and after, both with the same options:

   | | base | sector 27, just joined | sector 27, `--settle 24` | fight | Hex PvP, 8 |
   |---|---|---|---|---|---|
   | all | 2,420 to 1,970 | 41,600 to 17,500 | 41,700 to 10,100 | 35,300 to 30,900 | 10,840 to 8,510 |
   | the most in one second | 4,470 to 2,550 | 221,900 to 19,500 | 222,400 to 10,500 | 70,700 to 39,900 | 22,100 to 14,200 |
   | block snapshots | 370 to 165 | 36,000 to 12,500 | 36,000 to 4,900 | 6,570 to 2,570 | 1,740 to 810 |
   | state snapshots | 310 to 70 | 715 to 116 | 715 to 113 | 535 to 140 | 1,510 to 118 |

   The server's longest `NetServer.sync` in sector 27: 63, 66 and 95 ms before, 15.5, 15.6 and 16.3 after, in three pairs side by side. **Its mean went up**
   there, from 0.33, 0.36 and 0.41 ms a tick to 0.46, 0.45 and 0.42: the changes have to be worked out. In Hex PvP the mean is the same.
   Mutation check: 16 faults, 6 of which the specs missed at first. One was a check that could never fail, and is gone. One is left: the order of the rows, which only makes the packets longer.

3. `lane/network-03-entities`: the units, as above. Before and after, from the second slice's code:

   | | base | sector 27, `--settle 24` | fight | Hex PvP, 8 |
   |---|---|---|---|---|
   | all | 1,970 to 1,890 | 10,100 to 6,770 | 30,900 to 11,800 | 8,510 to 5,360 |
   | the most in one second | 2,550 to 2,470 | 10,500 to 7,250 | 39,900 to 17,000 | 14,200 to 9,370 |
   | entity snapshots | 1,690 to 1,610 | 4,940 to 1,660 | 27,600 to 8,540 | 6,620 to 3,480 |

   `NetServer.sync`'s mean, three pairs: fight 1.08, 1.12, 1.12 ms before and 0.89, 1.14, 0.92 after; Hex PvP 0.46, 0.46, 0.45 and 0.40, 0.46, 0.40.
   Mutation check: 16 faults, 5 of which the specs missed at first. One made no difference and its line is gone. All are caught now.

4. `lane/network-05-digits` (begun as `-04-`): the digits, as above. Before and after, from the third slice's code:

   | | base | sector 27, `--settle 24` | fight | Hex PvP, 8 |
   |---|---|---|---|---|
   | all | 1,890 to 1,520 | 6,770 to 6,300 | 11,800 to 9,490 | 5,360 to 4,490 |
   | the most in one second | 2,470 to 2,070 | 7,250 to 6,780 | 17,000 to 14,200 | 9,370 to 7,600 |
   | entity snapshots | 1,610 to 1,230 | 1,660 to 1,190 | 8,540 to 6,180 | 3,480 to 2,610 |

   `NetServer.sync`'s mean, three pairs: fight 0.90, 0.74, 0.73 ms before and 0.88, 0.81, 0.76 after; Hex PvP 0.49, 0.34, 0.37 and 0.42, 0.35, 0.37.
   Mutation check: 8 faults, 3 of which the spec missed at first. All are caught now.
   **Tried and dropped:** an entity whose changed bytes are at the places of the last one of its class sends only the bytes. That takes another 6 % off the entity
   snapshots in the fight and 12 % in Hex PvP, for some ninety lines more and a slower server.

   Beside `api/Clients.spec`, `NetClient.spec`'s first script failed, on main too: a client's `Time.runTask` waited in the shared `Timer` for the next spec.
   `tests/globals.luau` clears it before each spec now.

5. `lane/network-06-joining`: the world on joining, as above.

   | | base | Hex PvP, 8 | fight | sector 27 |
   |---|---|---|---|---|
   | bytes | 8,313 to 4,481 | 43,158 to 20,989 | 73,384 to 35,762 | 376,527 to 220,384 |
   | the server: ms to deflate | 6 | 47, 63, 47 | 70, 70, 70 | 427, 300, 301 |
   | instead: ms to pack | 9 | 32, 54, 34 | 57, 56, 58 | 368, 232, 239 |
   | the client: ms to inflate | 5 | 13, 23, 13 | 22, 21, 22 | 189, 115, 110 |
   | instead: ms to unpack | 7 | 26, 46, 29 | 45, 45, 46 | 310, 186, 192 |

   At 50 KB a second, sector 27 is there 3 seconds sooner. Interpreted, as a client runs what isn't native, unpacking takes some 90 ms more than inflating did in Hex PvP and
   140 in the fight, of the 740 and 1,560 that all of the loading takes. It rests between its parts, so a loading screen goes on.
   **What is left** of sector 27's 220 KB: 77 are the times at which items came into bridges and junctions that are jammed. They are long past, and what is past could be sent as one
   number, if only there. The rules are 1.5 KB, as JSON.
   **Tried and dropped:** links up to 100 tiles far as distances: in a small world too much looks like one. Columns for the entities as for the buildings: they are few, and of many kinds.
   Mutation check: 36 faults, 20 of which the specs missed at first. Some of those only make a packet longer. Four were in checks that never made a difference: they are gone. The rest are caught now.

6. `lane/network-08-writing` (begun as `-07-`): the server writes the world in less time, as above. `tools/wire/pair`, the medians of three runs, ms:

   | | base | Hex PvP, 8 | fight | sector 27 |
   |---|---|---|---|---|
   | to write it | 20 to 18 | 66 to 54 | 144 to 122 | 632 to 468 |
   | to pack it for whoever comes first | 6 to 7 | 34 to 36 | 71 to 71 | 284 to 304 |
   | to pack it for the next | 6 to 5 | 35 to 18 | 69 to 39 | 277 to 225 |

   The bytes and the hashes are the same in all of them. In a small world the map isn't what takes the time. Packing for the first takes some 5 % more in the larger worlds, in most of the runs.
   Mutation check: 42 faults, 12 of which the specs missed at first. Eight are caught now. Four are left. Three write to the buffer that `writeMap` had before it made room: it always has room there, as it
   begins with twice a piece. The fourth leaves out the comparison of how many kinds a grid has, which follows from its cells unless two blocks lie over each other.

7. `lane/network-10-entering` (begun as `-09-`): entering a place, as above. `sh tools/frame/enter.sh`, the middle of three runs each, taken in turn:

   | | script, ms | bytes from the server | their seconds at 50 KB a second |
   |---|---|---|---|
   | the scripts begin | 609 to 317 | 719,461 to 214,178 | 14.4 to 4.3 |
   | the loading screen | 1,353 to 1,096 | none | |
   | the menu, until the player joins | 1,301 to 1,094 | none | |
   | joining, up to the world | 336 to 296 | none | |

   The maps are 309 KB of it and their pictures 196. Those were made with stand-in colors for the blocks, as Maven Central lacked a file that `tools/sprites/run.sh` needs. With
   other stand-ins they were 126, so the real gain is some 435 to 505 KB: nine to ten seconds.

## What is left

Nothing of it is begun. By size:

1. **The texts** are nearly all of what a start still waits for: 200 KB in English, and as much again or more in another language, as they are in the files. gzip makes
   56 KB of the English ones, and 132 of the 522 that a Russian player gets: eight seconds less for them.
2. The times at which items came into jammed bridges and junctions, in the world of a large base (5, above).
3. The rest of what writing a small world takes, much of which is the rules, as JSON.
4. A bad connection, 200 ms and 5 % lost, with bursts: `tools/wire --delay --loss` plays the first two. Nobody has looked at how evenly units go on with them.
