# Lane: parallel

See [LANES.md](../LANES.md). What could go to another processor core (Roblox's Parallel Luau: Actors, `task.desynchronize`, `SharedTable`), and what that would save.

## What Roblox's documentation says

[Parallel Luau](https://create.roblox.com/docs/scripting/multithreading) and the reference of `Actor` and `SharedTable`, read on 2026-12-25:

- Code under an Actor runs beside others only after `task.desynchronize()`, or in `ConnectParallel` and `BindToMessageParallel`. Scripts of one Actor never run beside each other.
- An Actor has a Luau VM of its own: its own copy of each module, and no table shared. A message's arguments are copied.
- `require` can't be called while out of turn. `src` requires many modules on first use, so whatever goes to an Actor has to have all of its modules loaded before.
- "Even in parallel, long computations can block execution of other scripts and cause lag."

**The last one decides everything.** If a frame waits until all that runs out of turn is done, one Actor that works while nobody else does saves nothing: the server stands still as long as before. Then only this helps: several Actors at once, or the game's own
update out of turn too, beside them. The documentation doesn't say it outright, so the probe asks.

## The probe (`lane/parallel-01-probe`, a draft that isn't merged)

```sh
. tools/env.sh && mkdir -p build && rojo build tools/cores/probe.project.json -o build/Cores.rbxl
```

It runs by itself in an otherwise empty place, first on the server and then on the client, and prints one text for each. They stay in the attributes `Server` and `Client` of `ReplicatedStorage.CoresProbe`. `Probe.luau` says what it asks.
It was run in Lune against a stand-in for Actors, which shows that it gets through, and nothing about Roblox. **No numbers yet.**

## What there is to gain, at most

Interpreted, under Lune in a container, 2026-12-25, main at ed497b3c. As if handing the work over cost nothing and nothing had to wait for it:

| work | scene | ms of it | of |
|---|---|---|---|
| flow fields (`Pathfinder.run`) | sector 27, 100 units fight, walls fall (`tools/paths base`) | 3.65 | an update of 93: **3.9 in 100** |
| the same | 400 units (`tools/crowds --units 400 --as none`) | 0.01 | an update of 59.5 |
| units that push each other (`PhysicsWorld.update`) | 400 units | 1.86 | 3.1 in 100 |
| units' marks for others' ways (`AvoidanceProcess.process`) | 400 units | 0.54 | 0.9 in 100 |
| **packing the world for who joins** (`WorldPack.pack`) | sector 27 | **1,130** | the server stands still for 1,710: **66 in 100** |
| the same | Hex PvP, 8 players | 155 for the first, 66 for the next | 231 and 142: 67 and 46 in 100 |

- The first four are what upstream itself gives to threads. Each needs an answer in the same update or the next one, and none is worth 4 in 100 even at no cost. Sector 27 mostly has two fields under way at once, so if a frame waits for its Actors, two of them would save half of 3.9.
- Packing reads nothing of the game. What the world is, is in the stream that was written in that tick: one buffer goes in, one comes out, and when it is there makes no difference to the game.
- What a pack is made of, sector 27: deflate 600 ms, the grids 140, 33 and 140, reading the stream 135, the buildings' rows 85. Writing the stream before it (580 ms) reads every building, so it stays where it is.

**So packing is first, and not the pathfinder.** The pathfinder's seam waits for the probe's numbers.

## Packing by and by (`lane/parallel-02-packing`)

It needs no other core. `World.packLater` (docs/API.md) gives the host the packing of whoever joins with deltas as a function to run when it likes. The world is still written in the tick in which they join, so
what they get is the same to the byte. `Provider.take` hands out nothing from the world on until it is packed, and then all of it in its order.

- `roblox/server/Game.luau` runs it in a coroutine after each update, for what the update left of a sixtieth of a second, or a quarter of what it took: at least 4 ms and at most 12 (`Game.PACK_...`). `Threads.rest` is where it yields, only for that coroutine.
- One after another, in the order they came: they share `Provider.grids`, and each is faster for the one before.
- Where nobody plays yet, it is packed at once, as before. So it is as a round begins or a campaign travels (`Connections.together`), where everyone waits anyway.
- A world that ends takes what waits for it along. A fault is warned of, and the player gets upstream's stream.
- `GridCoder`, `WorldPack` and `Zlib.adler32` rest too now, and deflating does every 1,024 bytes instead of 8,192. The longest stretch without a rest is 8 ms in sector 27 here, 2 in Hex PvP.

Interpreted, under Lune in a container, 2026-12-25, in turns, ms that the server stands still as one more joins:

| scene | before | after | the slices after it |
|---|---|---|---|
| sector 27 | {S1} | {S2} | {S3} |
| Hex PvP, 8 players | {H1} | {H2} | {H3} |

What is left is writing the stream (`NetworkIO.writeWorld`). It reads every building in one tick, so it can be neither put off nor given to another core.
