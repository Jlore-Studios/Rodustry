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
of the server's block snapshots. **The bytes and the hash are the same in every run**, so one is enough. The milliseconds are not: take three in turn.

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

- **The block snapshots come all at once**, every six seconds: 195 KB in one tick in sector 27. Most of that would be lost.
- A world is nearly all `writeMap`. Of a small one's 8 KB, 4 are the content header, which is the same for everyone.

## Next

1. Block snapshots over the six seconds, and only what has changed. The state snapshot the same way.
2. Entities: numbers with fewer digits, and what is far from the player less often.
3. The world on joining: its bytes, and the time that writing it takes the server.
4. From entering a place to the first tile.
5. A bad connection: 200 ms, 5 % lost, bursts.
