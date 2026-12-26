# Lane: roughnet

See [LANES.md](../LANES.md). What a server works out and sends only so that somebody sees it, and what a client does to take it in. This may be late, rounded or left out where
nobody can tell and there is much of it. The game on the server stays the same to the bit.

## How much it is

`tools/wire/share.luau` plays a world as the demo place's server does, with clients that say what came, and `bench/native-falls.sh` says what groups of functions take of it,
with everything interpreted and no clock in the code:

```sh
. tools/env.sh
export GROUPS='snapshots=NetServer.sync;legs=LegsComp.update;intents=share.take,players.act;take=share.flush;client=share.client'
SCENE=walk LENGTH=2 sh bench/native-falls.sh tools/wire/share 100 spent        # walk fight sector base hex round. Half a minute, sector and base longer
```

On `main` at c593d9ec, an update of two ticks, in 100 of the update:

| | an update, ms | snapshots | insects' legs | what players send | the rest that is only seen |
|---|---|---|---|---|---|
| `walk`: 400 units on the path, 36 turrets, 1 player | 33.2 | 6.4 | 2.1 | 0.1 | 0.6 |
| `hex`: the bench's Hex PvP, 8 players | 11.2 | 7.4 | 0 | 1.9 | 2.0 |
| `round`: a played round of it, 8 players | 7.0 | 7.5 | 0 | 3.0 | 1.7 |
| `sector`: sector 27, 1 player at the core | 40.1 | 2.2 | 0 | 0 | 0.5 |
| `base`: sector 27 with a hundred units that fight | 61.8 | 2.4 | 0.4 | 0 | 1.0 |

Snapshots go by the clock, five a second, and a server that is late has fewer and longer updates. So their share grows with the length of an update: `walk` has 3.9 with one tick, 6.4 with two.
**They come in lumps**: one update in six has all of it, some 13 ms in `walk`.
