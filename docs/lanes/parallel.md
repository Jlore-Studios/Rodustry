# Lane: parallel

See [LANES.md](../LANES.md). What could go to another processor core (Roblox's Parallel Luau: Actors, `task.desynchronize`, `SharedTable`), and what that would save.

**In short: nothing is worth an Actor today.** A frame waits for its Actors, so they save time only where one piece of work can be split over several of them. No such piece of an update reaches 4 in 100 of it, not even if
handing it over cost nothing. What stood still for longest, an autosave, needed no other core but a pause: it is cut in slices beside the game.

All times here are interpreted, under Lune in a container with 4 cores, 2026-12-25, unless they say Studio.

## What Roblox does

[Parallel Luau](https://create.roblox.com/docs/scripting/multithreading) and the reference of `Actor` and `SharedTable`, and a probe that ran twice in Studio (0.751, 8 cores and 16 threads). The probe is `tools/cores`, and its whole
output is a comment on the pull request #637. **Roblox's own server is still to come**: until then, count on 2 to 4 cores there.

- **A frame waits for its Actors.** While one worked for 60 ms, no ordinary event came. So one Actor beside ordinary code saves nothing, and neither does it for work that nobody waits for: that has to be cut in slices either way.
- Several do run at once: 4 did 50 ms of work in 13.4, 8 did 123 in 16.7, 16 ran at once at most. Code that is out of turn itself has them beside it.
- `task.desynchronize` takes 0.14 ms, `synchronize` 0.05. An Actor begins 0.1 to 0.2 ms after the code that sent the message has ended. On the server its answer reaches ordinary code with the next Heartbeat, 14 to 16 ms later.
- 1 MB costs 0.3 ms to send and 0.25 to answer with. A buffer in a `SharedTable` costs as much. 32 Actors with a small module take 20 MB.
- An Actor has a Luau VM of its own: its own copy of each module, and no table shared. `require` can't be used out of turn, for a module that is loaded either.

So with K cores beside each other, work of P ms gains P · (1 − 1/K), less 0.3 to 0.5 ms and what it takes to gather the input.

To run it, in an otherwise empty place (it is no part of the game, and nothing here requires it):

```sh
. tools/env.sh && mkdir -p build && rojo build tools/cores/probe.project.json -o build/Cores.rbxl
```

It goes first on the server and then on the client, for some two minutes, and prints one text for each. They stay in the attributes `Server` and `Client` of `ReplicatedStorage.CoresProbe`. `Probe.luau` says what it asks.

## What of an update could go

As if handing it over cost nothing. In 100 of the whole update:

| work | 400 units | hex | bullets, heavy | what stands in the way |
|---|---|---|---|---|
| units that push each other (`PhysicsWorld.update`) | 3.0 | 1.8 | 2.3 | 1.3 ms: with 4 cores and a round trip 1 in 100 is left |
| units' marks for others' ways (`AvoidanceProcess`) | 0.8 | | | |
| units' targets | 4.4 | 4.5 | 6.2 | 63 searches of 30 µs, each in the middle of one unit's update, after what the units before it did |
| units' next steps (`getPathPosition`) | 4.2 | 6.6 | | 99 of 19 µs, the same |
| aim (`Predict.intercept`) | 4.5 | 2.1 | 4.8 | 689 of 2.9 µs, whose input is as large as the work |
| line of sight | 0 | 0.2 | 0.2 | |
| flow fields (`Pathfinder.run`), sector 27 | | | | 3.4 to 3.9 there, mostly two at once: 2 at most |
| players' snapshots | | 2 to 2.9 | | reads every unit's tables, which an Actor doesn't have |
| unloaders' searches | | | | half of 3.7 ms of 40, and the time is the memory it reads, which would have to be read to send it |

The update is 44 ms in the first scene, 28.3 in the second and 13.3 in the third. The four in the middle can't be gathered and done at once without another order of things, which is another world hash.

**A big order's long ticks.** `ControlPathfinder` works out what connects the edges of a cluster, 12 by 12 tiles, when a search first comes there. What nobody knew yet, of the longest ticks:

| scene | tick, ms | such clusters | their ms | in 100 of all ticks |
|---|---|---|---|---|
| hex5, 620 ticks | 101 (the first), 42, 39, 30 | 39, 32, 21, 23 | 24, 19, 12, 11 | 1.6 |
| hex, 60 ticks | 105, 54, 51, 51 | 50, 47, 44, 47 | 21, 21, 19, 19 | 4.8 |
| serpulo, 45 ticks | 130 (the first) | 81 | 35 | 9.7 |

- A search asks for one after the other, and needs the answer to know the next. So they can't be split within a tick, only be done ahead.
- **Tried: all clusters of the map ahead**, for each team with a core, into what is kept by content. The world's hash is the same. In hex5 it takes 14, 15 and 8 ms off three ticks of 600 (559, 1 and 539), and nothing off 511, one run each.
  In hex it takes nothing off. For that it costs 700 to 800 ms in all, 0.07 for each cluster, and 60 MB. Actors could take a part of the 700 ms, not the memory. Left out.

## Autosaves (`lane/parallel-04-saves`)

A campaign's save is two things: writing the world down, which needs the game as it is in that tick, and making that small, which needs only the bytes. The second takes most of the time.

| | before, ms | now, ms | and in slices |
|---|---|---|---|
| a player's own game, sector 27 (`SaveSlot`) | 2,073, 2,092, 2,566 | 415, 422, 447 | 1,200 |
| a server's campaign, 1,500 buildings, 256 by 256 | 210 | 90 to 100 | 90 |
| 250 by 250, the second sector | 190 | 60 to 70 | 110 |
| 298 by 298, the third | 230 | 70 to 80 | 130 |

- **In a player's own game** (and for who plays as a host): `Saves.update` calls `SaveSlot.saveBeside`, which has `SaveSlot.capture` write the world and `Threads.beside` do the rest. `HostApplication` has had that queue for long. Part of the gain is that what the
  save says of itself is read from the bytes, not from the file, which had to be inflated for it.
- **On a server**: `World.captureCampaign` returns a function that finishes the save. `roblox/server/Campaign` gives it to `Game.later`, which goes on with it for 3 to 12 ms after each update, as much as is left of a tick.
- Until it is through, the slot's file is the one before and `SaveSlot.raw` holds the newer. **Whoever reads the file calls `settle()` first**; whoever writes a newer one, or deletes it, sets `raw` to nil. The specs ("an autosave is what the world was then",
  "what is captured of a campaign", "the world goes on while a save is deflated") fail without any one of these: `raw` left in `save`, `delete` or as the game closes, no `settle` in `load`, `exportFile` or as it closes in the menu, a picture that isn't a copy, a later
  state that doesn't overtake, the zip's time or the saves read late.
- A save that somebody waits for (leaving a sector, the menu's button, a server that closes) is still made at once.
- If the server stops for good within the second or so in which it finishes one, the store has the one before it, two minutes older. The save as a server closes is made at once, so only a crash does that.

**What is left of it** is the writing, 420 ms in sector 27. It reads every building, so it can only be spread over ticks if the world stood still, or be made cheaper.

## Left out

- **Packing the world for who joins**: the lane entry has it, in slices (#640, `src/net/WorldJobs`). A first version of this lane, `lane/parallel-02-packing`, is superseded by it.
- **Players' snapshots and their compression**: see the table.
- **Reading a world on a client that joins**: the client shows a loading screen meanwhile and already rests. A frame waits for an Actor too, and what is read becomes tables, which can't be handed over.
- **Baking the floor**: is in slices already (`Sheets`, 10 ms a frame). Several Actors would need the texture's pixels each (3.7 MB a chunk, and 20 MB for the Actors).
- **Lights**: 3 to 6 in 100 of a fight and 7 of sector 27 (light.md), of which 2 to 3 could be kept or moved.
- **Fewer steps a tick for the ways** (`PathClock`): other hashes.

## Next

Nothing, until the probe's numbers from Roblox's own server are there. If it has 8 cores or more, only pushing gets better, and stays under 2.6 in 100.
