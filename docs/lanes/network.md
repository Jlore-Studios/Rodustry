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
lune run tools/wire hex --from build/before     # another checkout's (tools/bases/pair says how to make one)
```

The worlds are `tools/wire/worlds.luau`'s: `base` (2 players, one base, 22 units), `sector` (sector 27 of Serpulo, 14,833 buildings that are
updated, 2 players), `fight` (the bench's `serpulo`: 16 bases, 316 units, 4 players) and `hex` (the bench's round with 8 players). Twelve seconds hold two
of upstream's rounds of block snapshots. **The bytes and the hash are the same in every run**, so one is enough. The milliseconds are not: take three in turn.

`tools/place` measures the whole demo place with a crowd, and `tools/play` with FRAME=1 a whole client.

## The baseline

Main as of cb439ac2, bytes a second to one client, with what `Frames` puts around each packet:

| | base | sector 27 | fight | Hex PvP, 8 |
|---|---|---|---|---|
| all | 2,300 | 41,600 | 35,300 | 10,100 |
| the most in one second | 4,470 | 221,900 | 70,700 | 22,100 |
| entity snapshots | 1,520 | 4,790 | 27,600 | 5,680 |
| block snapshots | 440 | 36,000 | 6,570 | 2,080 |
| state snapshots | 310 | 715 | 535 | 1,570 |
| the world on joining, bytes | 8,400 | 376,000 | 73,400 | 43,200 |
| the same before it is deflated | 35,500 | 2,490,000 | 465,000 | 215,000 |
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

To write a building settles it (`Idle.settled`), which changes nothing in the world: the hashes of `tools/wire` are what they were.

## Done

1. `lane/network-01-measure`: `tools/wire`, and the baseline.
2. `lane/network-02-blocks`: the above. Bytes a second to one client, before and after:

   | | base | sector 27 | fight | Hex PvP, 8 |
   |---|---|---|---|---|
   | block snapshots | 440 to 165 | 36,000 to 4,900 | 6,570 to 2,570 | 2,080 to 810 |
   | state snapshots | 310 to 70 | 715 to 113 | 535 to 140 | 1,570 to 118 |
   | the most in one second | 4,470 to 2,550 | 221,900 to 10,500 | 70,700 to 39,900 | 22,100 to 14,200 |

   Sector 27 is measured with `--settle 24` here, once the client has all; in its first seconds it gets 17,500, and 19,500 at most. The server's longest `NetServer.sync` there: 63, 66 and
   95 ms before, 15.5, 15.6 and 16.3 after, side by side. On average it is 0.33 to 0.41 ms a tick before and 0.42 to 0.46 after.
   Mutation check: 16 faults, 6 of which the specs missed at first. One was a check that could never fail, and is gone. One is left: the order of the rows, which only makes the packets longer.

## Next

1. Entities: numbers with fewer digits, and what is far from the player less often.
2. The world on joining: its bytes, and the time that writing it takes the server.
3. From entering a place to the first tile.
4. A bad connection: 200 ms, 5 % lost, bursts.
