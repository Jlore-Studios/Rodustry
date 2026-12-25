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
