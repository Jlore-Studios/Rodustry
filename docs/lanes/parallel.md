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

**Studio, 2026-12-25** (0.751, 8 cores and 16 threads, twice; the whole text is a comment on the pull request #637). Roblox's own server is still to come: until then, count on 2 to 4 cores there.

- **A frame waits for its Actors.** While one worked for 60 ms, no ordinary event came. So one Actor beside ordinary code saves nothing, and neither does work that nobody waits for: it has to be cut in slices either way.
- Several Actors do run at once: 4 did 50 ms of work in 13.4, 8 did 123 in 16.7, 16 ran at once at most. Code that is out of turn itself (`task.desynchronize`) has them beside it.
- An Actor begins 0.1 to 0.2 ms after the code that sent the message has ended. On the server its answer reaches ordinary code with the next Heartbeat, 14 to 16 ms later, never sooner. On the client it was there after 0.5 ms, but not before the next Heartbeat in a round trip either.
- 1 MB costs 0.3 ms to send and 0.25 to answer with. A buffer in a `SharedTable` costs as much.
- 32 Actors with a small module take 20 MB. `require` can't be used out of turn, for a module that is loaded either.
- So an Actor's answer is one tick late, or the game itself has to run out of turn. Only work that can be split over several and used a tick later can gain.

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
