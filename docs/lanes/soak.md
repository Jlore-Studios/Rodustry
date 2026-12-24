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

## Faults found

`lane/soak-01-rounds`:

1. In a campaign on a server, no two units could be sent anywhere together: each such command failed. `Campaign.new` had put a
   stand-in for `Core.executor`, which did nothing, so that no save wrote a picture. `tests/api/CampaignUnits.spec.luau`.
2. A server with `attack` (or `pvp`) on a map whose enemy builds its own bases, as `veins`, didn't start. `Server.playlist`
   looks at the maps, which launches the game, before `Server.start` gives it its files, and the bases' parts were read at the
   launch only. `tests/roblox/PlaysAttack.spec.luau`.
3. A player's program waits on the server for its minute (`Texts`). One who wrote `/sync` meanwhile never saw their program
   again: the server tells everyone of it but its writer, whose client had forgotten it. `tests/roblox/Edits.spec.luau`.

## Looked at and found right

Ours does here what Java's game does, so leave it:

- A client can lack a block that is being built: `Build.beginPlace` asks `validPlace` on the client too, and a unit that stands a
  few pixels elsewhere there is in its way. It comes with the finished block, or with `/sync`.
- A building's health on a client can be higher than the server's: a client heals what the bullets it sees hit, and hears the
  server's number only once it changes there.
- "Missing entity" and "Block ID mismatch ... Skipping block snapshot" on a client: a snapshot isn't ordered with what was built or
  taken down since it was written. The next one is right.
- With packets lost, a conveyor can be turned another way on one client: `rotateBlock` is unreliable.
- `power.status` differs between the sides for seconds: each works out its own graphs.
- In a campaign `rules.researched` is put together as the world is sent, and is old on the server at any other time.
- Conveyors, conduits and storage aren't in `Groups.build` while they sleep or if they never update: count buildings by the tiles.
- A program differs while it waits for its minute: the writer has it at once, the others when it is through.
- A sector that is loaded takes its last entity's id from its map, so ids jump there. They grow by some thousands an hour of
  play besides, of 2,147,483,645.

## Decisions

- Memory is measured after a collection, for all the sides together.
- What is still changing on the server during the last two seconds of a pause isn't compared.
