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

**On a client** (`READS=1`, the first client's units are read as `NetClient.entitySnapshot` does): a snapshot of `walk` takes 3.9 ms of one frame in twelve, of the usual fight 1.2, of the
bench's brawl 5.7, of Hex PvP 2.1. That is 2 to 3 in 100 of a crowd's frames, but a quarter more for the one that has it, which is the one that comes late at 60 frames a second.

So it is over 5 in 100 in a crowd and in Hex PvP, and under it in sector 27. The lane went on for the first two.

## Step 1: a unit that goes on as it went isn't sent each time (`lane/roughnet-01-share`)

Two things, each with its own switch.

**A unit's bytes are written in one go** (`UnitSync.write`, as `UnitSync.read` reads them since smallclient). They are the same to the bit; nobody can see anything. Each number took three calls
before. Switch: `UnitSync.on = false` on the server, or on a client for the reading.

**A unit that a client works out by itself isn't written** (`src/net/Steady.luau`, whose header has all of it). The server's snapshot says how fast each unit has really gone since the last one, and
clients go on at that speed once they are where it was (`EntityIO.beyond`). The server reckons what they show, and passes a unit over while that is right:

| | the most that it is off, with 300 units | with 60 |
|---|---|---|
| where it is | 1.5 world units on each axis, a fifth of a tile | 1/16, what places are rounded to |
| turned | 8 degrees; up to 60 for 2 snapshots (0.4 s) if it doesn't shoot. 4 if it does | none |
| legs of a mech | 16 degrees; any for 0.4 s | none |
| where it aims | 4 world units as it shoots; anywhere for 0.4 s if a gun only looks | none |
| health, shield | 1/50 of its most | the same |
| all else: that it shoots, its statuses, orders, items, team, boost | at once | at once |

Below 60 synced entities (`Steady.FROM`; players, fires and puddles count too) all is as before. Each unit goes at every fifth snapshot in any case, a new one twice, and all go when a client comes or its view jumps. What a player controls
always goes. Nothing is passed over in fog, or while a client without deltas is served. Off in `src`: `roblox/server/init.luau` sets `Steady.FROM = 60`. Switch: `Steady.FROM = math.huge` on the server, at any time.

Updates of two ticks, by the clock, everything interpreted, the middle of three runs in turns (`READS=1 SCENE=walk LENGTH=2 lune run tools/wire/long 100 3`; `FROM=60` for the fight and Hex, as the place has it; the others are at the most either way). Each scene had the same world hash all three ways:

| ms | before | in one go | and passed over |
|---|---|---|---|
| `walk`: an update with a snapshot | 30.53 | 26.44 | **23.98** (-21 in 100) |
| the others | 23.11 | 23.19 | 23.23 |
| all updates | 24.39 | 23.74 | 23.36 (-4) |
| a client reads one | 3.88 | 4.05 | **1.36** (-65) |
| KB of one | 4.54 | 4.54 | 1.90 (-58) |
| `fight`: with a snapshot | 9.25 | 8.02 | 7.31 (-21) |
| a client reads one | 1.20 | 1.25 | 0.53 (-56) |
| `crowd`, the bench's brawl: with a snapshot | 36.15 | 33.12 | 31.73 (-12) |
| a client reads one | 5.72 | 6.10 | 5.16 |
| `hex`: with a snapshot | 12.78 | 10.76 | 10.49 (-18) |
| a client reads one | 2.06 | 2.04 | 1.44 (-30) |
| `sector`: with a snapshot | 35.77 | 35.72 | 35.39 (-1) |
| a client reads one | 1.00 | 0.99 | 0.98 |
| `base`: with a snapshot | 58.27 | 57.53 | 58.08 |
| the others | 52.72 | 52.90 | 53.84 |
| a client reads one | 3.40 | 3.33 | 2.81 (-17) |

In sector 27 a server gains nothing that shows: the runs of `base` differ from each other by 2 to 4 ms with the same way. Only the client's reading is less there.

With 120 units the fight's bounds are a quarter of the way to their most, and a turn never waits. With updates as long as in the real app the share is larger, since snapshots go by the clock.

**In a brawl hardly any unit is passed over** (14 to 20 in 100): they turn, push and aim at something else all the time, and all of that is what a player looks at.

**What was wrong on the way.** Going on along the line from where a unit is *shown* to where it was told to be swings to and fro, whatever the bound: a client is behind, and the line is that of its own way. It
has to be the unit's own speed. And not its `vel`, which says how fast it means to go: in a crowd most are held up by others.

**Every way in which a client moves a unit has to know `goesOn`.** There are four: `EntityIO.interpolate`, `UnitSteps.glide`, `UnitSteps.stroll` (whom `FarUnits` carries by `vx` and `vy` in the frames between) and
`CrowdUnits`' `look()`. The last two came with #735 beside this step, went on along the old way for two spacings and then stood, and git showed no conflict. With both on a unit was up to 33 world units off with nothing lost,
and 49 after one lost snapshot. Now both go to the end of the way in one spacing, on at `goesX` and `goesY`, and stand after `EntityIO.GOES`; `Rough.till` and `Owed.till` are when that changes. The most is 0.08 units
(`net/Steady`: "a client's crowd and its strollers go on as EntityIO has them", nothing lost, one snapshot, two seconds, and the switch turned, in frames of one to three ticks: with even ones each way ends on a frame's edge, and four of the new rules could be
taken out unseen). The specs of either alone couldn't see it. `tools/mirror crowd=1 steady=4` plays both.

**In Studio** (the coordinator's run of #734: 400 units, `Steady.FROM` off and on in turns of 7 s, `CrowdUnits.FROM` at 40): units heard 12727 and 12864 against 6829 and 6689, packets 257 against 165, reading 20.9 against 12.1 ms a
second. Against the server's way half of the places were within 0.46 units and then 0.57, 95 in 100 within 1.37 and 1.53. No unit stopped and jumped. The server's time wasn't measured.

## Step 2: a snapshot of many units is written in three updates (`lane/roughnet-02-parts`, on step 1)

In a brawl step 1 has nothing to pass over, and all of a snapshot still was in one update of six and one frame of twelve. Now a server writes a third of the units (by their ids) in each of three updates, one after
another (`Connections.PARTS`, `Provider.beginParts`). Each unit goes as often as before and always at the same time of its own round, so what a client shows of it is what it showed before.

- As many parts as there are updates between two snapshots less one, so that they are through before the next. What isn't goes with the next one's first part.
- Whole, as before: fewer than 60 synced entities (`Connections.PARTS_FROM`), fog, a client without deltas.
- `Steady` counts by the time of each unit's own last snapshot (`had.at`), and `Game.pace` by the bytes of all parts.
- **Off, on the host too**, since Studio showed no gain (below). To turn it on: `Connections.PARTS = 3` on the server, at any time.

**In Studio** (the coordinator's run, `Connections.PARTS` at 1 against 3): a server's update 9.4 against 10.0 ms with 121 units, 26.8 against 26.8 with 401. 95 in 100 within 50.0 against 52.1 ms, the longest 70 against 66. The gain that
Lune shows below, for the updates that write a snapshot, didn't come out there. What a client reads in a frame wasn't part of that run.

What a player could see: units that appear or begin to shoot in the very same moment do so within two updates of each other, some 0.07 s, and not in one frame. Where each is doesn't change: it is
shown as it was one snapshot ago, whenever its own part comes.

As step 1's table, 72 updates, the middle of three runs in turns, both with step 1 (`WAYS=steady,parts`):

| ms | in one update | in three |
|---|---|---|
| `crowd`: an update that writes any of it | 32.14 | **27.93** (-13 in 100) |
| all updates | 26.35 | 26.62 |
| a client reads what came in a frame | 4.92 | **1.90** (-61) |
| `hex`: an update that writes any | 10.32 | 9.35 (-9) |
| all updates | 8.91 | 9.14 |
| a client reads | 1.31 | 0.50 (-62) |
| `walk`: an update that writes any | 23.88 | 23.71 (-1) |
| all updates | 23.19 | 23.77 |
| a client reads | 1.39 | 0.52 (-63) |
| `fight`: an update that writes any | 7.23 | 6.92 (-4) |
| all updates | 6.64 | 6.78 |
| a client reads | 0.50 | 0.21 (-58) |

**It costs a little**: all updates together are 1 to 3 in 100 longer in these runs, in every scene, since each part has its own packets. It is for the long ones. The world's hash is the same both ways in each scene
(without `READS=1`: with it the client's units take ids and chances of the same process, and a unit's first snapshot comes in another update).

**What went wrong on the way.** The rules of both steps were taken out one at a time to see a spec fail, and the first such run was worth nothing: one of the specs failed before anything was taken out, so each looked caught.
Five of step 1's were not. Run the specs on the unchanged code first.

With main as of 383eed746 again: `crowd` 33.30 against 28.96 (all updates 27.54, 27.84), a client reads 5.32 against 1.96; `walk` 26.48 against 25.58 (25.23, 25.62), 1.62 against 0.54.

## What is left, and why the lane stops

With both steps on (`STEADY=60 PARTS=3`), in 100 of an update of two ticks:

| | an update, ms | snapshots | insects' legs | what players send |
|---|---|---|---|---|
| `walk` | 31.8 | 3.0 | 2.2 | 0.1 |
| `crowd` | 32.1 | 4.1 | 1.3 | 0.6 |
| `hex` | 11.1 | 4.0 | 0 | 2.0 |

`snapshots` has to name `NetServer.writeEntitySnapshotsAll` too, since the later parts aren't written within `NetServer.sync`. All of a snapshot is less than 5 in 100 in each scene now, so nothing that is done to it can take that much off
an update. The rest of an update is the game. What a client reads is 2 ms in one frame of four in a brawl, and half a millisecond in a crowd that walks.

## Not done

Insects' legs on a server (2 in 100 of `walk`): their feet count, for what drowns and what splashes.

`lane/network-12-lossy` (of another lane, without a pull request) has ways for a bad connection in the same places, `EntityIO.readSync` and `UnitSteps.glide`. Whoever takes it up: a unit that `goesOn` needs none of them.
