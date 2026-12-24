# Lane: soak

See [LANES.md](../LANES.md). Hours of play in one process, to find what goes wrong only with time: errors that Roblox prints
and forgets, clients whose world is no longer the server's, memory and ticks that grow, rounds that don't end.

## The tool

```sh
lune run tools/soak mode=hexPvp players=3 minutes=20 length=4 as=server seed=5
```

`tools/soak/init.luau` lists the arguments. The same arguments play the same game, so a fault comes back by its line.

- `server.luau` starts the real `roblox/server` on the remotes of the specs (`tests/roblox/place.luau`). `client.luau` is the port
  as a client runs it on the real `HostNet`, but without a screen. Each has a set of modules of its own (`bench/loader.luau`),
  so each has its own `Vars`: about 110 MB and some seconds each.
- `acts.luau` is what a player does, some three things a second. Every 90 seconds somebody goes to the menu, or out of the
  place, and comes back later. Units come for the players and against them, and the cores are filled up.
- `Soak.luau` has everyone pause for 14 seconds every so often, and then holds each client's world to the server's
  (`look.luau`). What was still changing on the server is left out. Then every update that a resting building is spared, on
  each side, is done and held to what is made up for it (`tools/bases/check.luau`).
- `tests/roblox/Soak.spec.luau` is two minutes of it, in the tests.

What isn't in it: the screen, the dialogs and the sounds, and how Roblox itself carries packets and stops threads.
