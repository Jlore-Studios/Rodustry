# Lane: soak

See [LANES.md](../LANES.md). Hours of play in one process, to find what goes wrong only with time: errors that Roblox prints
and forgets, clients whose world is no longer the server's, memory and ticks that grow, rounds that don't end.

## The tool

```sh
lune run tools/soak mode=hexPvp players=3 minutes=20 length=4 as=server seed=5
lune run tools/soak mode=sandbox players=1 minutes=2 every=1 length=4 plots=40 zoo=1 watch=1    # a minute: many kinds, each rest checked
lune run tools/soak mode=campaign players=1 minutes=4 every=1 restart=1 plots=40 length=4       # one server after another
lune run tools/soak/lacks 2                           # each kind of block without the second thing it needs, and with it again
MENU=1 sh tools/soak/hands.sh 21 3                    # the whole client with random hands, for three minutes of the clock
```

`tools/soak/init.luau` lists the arguments. The same arguments play the same game, so a fault comes back by its line.

- `server.luau` starts the real `roblox/server` on the remotes of the specs (`tests/roblox/place.luau`). `client.luau` is the port
  as a client runs it on the real `HostNet`, but without a screen. Each has a set of modules of its own (`bench/loader.luau`),
  so each has its own `Vars`: about 110 MB and some seconds each.
- `acts.luau` is what a player does, some three things a second. Every 90 seconds somebody goes to the menu, or out of the
  place, and comes back later. They change files that they keep, in a data store that is slow and fails now and then, and have
  to find them again as they left them. Units come for the players and against them, and the cores are filled up.
- `Soak.luau` has everyone pause for 14 seconds every so often, and then holds each client's world to the server's
  (`look.luau`). What was still changing on the server is left out. Then every update that a resting building is spared, on
  each side, is done and held to what is made up for it (`tools/bases/check.luau`).
- `place.luau` is what a place's owner has their server do: the next round, on from a save, let somebody out, a kick, another look. With
  `restart` the server closes and the next one goes on with what the data stores hold. What was saved is held to what comes of it.
- `owner.luau` is what a campaign's owner asks for (`owner=1`, each second): research, launches with a loadout and cargo of their own, what launch pads
  and accelerators do, rules, names, icons, a sector given up, the map, a wave. If there is no launch pad, the server puts one down.
- `plots` has the server put down buildings of every kind with sources among them, `zoo` brings units of every kind, and `watch` holds each
  update that a resting building is spared to `catchUp` all the time, on the server and the clients. `uneven` gives the clients frames of any length.
- `lacks.luau` is no soak: it feeds each kind of block that consumes something, has it go without one of those things, loads it from a save and feeds it
  again, once with buildings that rest and once without, and prints which end up otherwise.
- `hands.sh` plays the whole client of the demo place (`tools/play`, which says what it needs): it clicks, drags, types and presses keys at
  random in every dialog and menu. Odd seeds stay in games of their own and the editor, even ones join the server.
- `fresh.luau` (`fresh=2`) asks again, in Java's way, for all that is kept or found on a shorter way, on each side: whom a turret finds among the buildings, which unit is
  nearest, who is in `Squares`, where a move ends. Enemies' buildings come and go beside turrets meanwhile, which players hardly ever bring about.
- `tests/roblox/Soak.spec.luau` is two minutes of it, in the tests.

What isn't in it: how the screen looks, the sounds, and how Roblox itself carries packets and stops threads.

## Faults found

`lane/soak-01-rounds`:

1. In a campaign on a server, no two units could be sent anywhere together: each such command failed. `Campaign.new` had put a
   stand-in for `Core.executor`, which did nothing, so that no save wrote a picture. `tests/api/CampaignUnits.spec.luau`.
2. A server with `attack` (or `pvp`) on a map whose enemy builds its own bases, as `veins`, didn't start. `Server.playlist`
   looks at the maps, which launches the game, before `Server.start` gives it its files, and the bases' parts were read at the
   launch only. `tests/roblox/PlaysAttack.spec.luau`.
3. A player's program waits on the server for its minute (`Texts`). One who wrote `/sync` meanwhile never saw their program
   again: the server tells everyone of it but its writer, whose client had forgotten it. `tests/roblox/Edits.spec.luau`.

`lane/soak-02-hours`:

4. A server whose game failed now and then, hours apart, stood still for good at the third time. "Three times in a row, each
   within a minute" was kept for a step that fails, but not for a script that Roblox stops or a campaign's journey that goes
   wrong halfway (`Game.unmade`). `tests/roblox/Start.spec.luau`.
5. One request to the data store that failed as a player came, and nothing of their visit was kept; as a campaign's server
   started, and it had no game. Both are asked for again now, twice. `tests/roblox/Kept.spec.luau`, `CampaignStore.spec.luau`.
6. A sign that the server doesn't take is put back on its writer's client by one block snapshot, which could be lost. Then the
   writer saw it for good, and nobody else did. `tests/roblox/Edits.spec.luau`.

`lane/soak-04-crowds`:

7. A crafter with two liquids that rests on a client, as a full cryofluid mixer, took on the wrong one for its current liquid with each block
   snapshot, and kept it: water, where the server and Java have cryofluid. The bytes don't say which it is, so the snapshot counted as nothing new.
   `tests/core/entities/IdleSync.spec.luau`.
8. A titan with a shot loaded and no hydrogen, as after a load, rested and never heard of the hydrogen that came: it stood still with an enemy in its
   range, and the enemy's `RtsAI` took it for harmless. A turret that doesn't reload didn't watch its liquids if one of them cools it, but a titan
   shoots with the other. `tests/core/world/blocks/defense/turrets/TitanRest.spec.luau`. The soak met it in `stronghold`.
9. In a campaign on a server, everyone lost what had been unlocked since their world was sent, once the rules were sent anew: the owner changed a
   campaign rule, a sector was invaded, or an attack began. The blocks left the build menu, and landing pads refused items. `rules.researched` was put
   together only as a world is sent. Java's guests lose it as well, but its owner is the host and doesn't. `tests/api/CampaignOwner.spec.luau`.
10. In a campaign on a server nobody could be voted out: its stand-in for the screens (`Vars.ui`) had no chat, and each message of a vote failed there. The
   end of the vote failed in the middle of a tick, half a minute after each try, which ended the round. One guest who wrote `/votekick` every few
   seconds had `roblox/server` stand still for good a little over a minute after they joined. `tests/api/CampaignVotes.spec.luau`.

`lane/soak-05-fog`:

11. In fog, a client's map stayed dark where units of its team had flown out of its view, and it let nobody build there, until they joined again. What is
   uncovered isn't sent: each side draws it along the units' way, and of units far from the view a client had one place a second (`EntityDeltas.FAR`) and
   a straight line between. After four minutes on `groundZero` 353 of 16,366 tiles were missing. `tests/api/Clients.spec.luau`.

`lane/soak-06-kept`:

12. Clients had units that weren't there any more, and that nothing took away until the next world: ones that went into a payload block, or were picked up. What must
   arrive goes out ahead of what may be lost (`Link.send`), and an update can be four ticks. So a client heard that a unit went and then, from a snapshot or `unitSpawn` of
   the same update, that it was there. `unitSpawn` arrives in order now, and snapshots that wait are dropped when a unit goes. `tests/api/UnitGone.spec.luau`.
13. A drill or crafter whose neighbor went could rest before its next dump had brought its turn (`cdump`) back among those that are left. If another neighbor came, it gave
   its next item to another one than Java's. `tests/core/entities/DumpTurns.spec.luau`.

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
- `rules.researched` of a campaign's server has what is unlocked while it plays as well (fault 9), and what has no place in the tech tree among it.
- Conveyors, conduits and storage aren't in `Groups.build` while they sleep or if they never update: count buildings by the tiles.
- A program differs while it waits for its minute: the writer has it at once, the others when it is through.
- A sector that is loaded takes its last entity's id from its map (`checkNextId`), so ids jump there, to 346,560 in
  `testingGrounds`. They grow by some thousands an hour of play besides, of 2,147,483,645, and a new round begins at 0.
- 27 rounds one after another in one process, of PvP, Hex PvP and Tower Defense each, and an hour of survival: memory, a tick's
  time and the ids are what the world of the moment needs. 900 different visitors in one round: some KB each, for
  `Administration.playerInfo`, which upstream keeps too and a new round empties. Joining takes no longer after 2,000.
- `EntityDeltas` counts its packets and snapshots to 65,535 and begins again, after some hours: both sides reckon with it.
- A client that loads a campaign's sector has a slower enemy than the server by `buildSpeedMultiplier`: `Logic.java` multiplies
  it on each side that loads the world, and the client got the product.
- What fog hides isn't on a client (`isSyncHidden`). An enemy that shoots in the fog is shown while it does, but one far from the client's view only
  within a second, and there it stands still for as long: such units are sent once a second (`EntityDeltas.FAR`, [API.md](../API.md)).
- With lasting fog (`staticFog`) a client still lacks some ten to fifty tiles that the server's units have uncovered, at the edges: a snapshot is a place every
  twelve ticks and not every tick, in Java as well. For the same reason it can refuse a block that is begun where a unit has only just come: the finished one comes.
- **A campaign's server for an hour**, on Serpulo, and on Erekir with a new server every 20 minutes, three players each and 42 and 22 rounds: memory, a tick's time
  and the ids are what the sector of the moment needs. Its owner did all they can ask for meanwhile.
- A miner has an item more on one side: `MinerComp` digs on both, and a snapshot puts it right.
- The derelict team's rules are in one side's `rules.teams` and not in the other's: they are made as somebody asks for them.
- `planetaryTerminal` has 9,300 buildings, and a tick takes 10 ms without native code.
- After a loss a campaign's server waits for its owner, who can begin again only where a campaign begins if that was their last.

- **A sector that is lost as the server closes** begins anew on the next one, or where the campaign begins.
- **Going on from a save, and on the next server** (`lane/soak-03-restarts`): tiles, buildings with their config, items and health, units with how much they
  carry as payload, rules and the wave, in sandbox, survival, Hex PvP, Tower Defense and campaigns on both planets, with buildings of every kind. All the same.
- **Buildings that rest**: 5.9 million updates that were spared, of 86 kinds, on servers and clients, as players built, set and took apart what is around
  them, with 1, 2 and 4 ticks in an update and frames of uneven length. Each would have done what is made up for it.
- **Each kind of block that consumes something, without its first, second or third consumer**, switched off, and full of what it makes, with a save
  between or none, and an enemy at last (`tools/soak/lacks.luau`, 138 kinds): but for the titan, all do at rest what they do awake.
- **Rules that change while buildings rest**: 48 of them one after another, on for two seconds and off again (a team's cheating and multipliers, what is
  banned, the unit cap, fog, the map's area, and so on), with one of each of the 138 kinds, some 77 of which were at rest. All did what they do awake.
- A mass driver has other items on a client while it shoots: each side shoots by itself, and a snapshot puts it right.
- "Error reading entity snapshot" as a player leaves: the snapshot came in the frame in which they did, and is read in the menu. `ArcNetProvider` posts packets in
  the same way, and so has the same window. It is one line in the console.
- `unitBuildSpeedMultiplier` of a team differs in Erekir's sectors: a world processor sets it on each side by its own clock.
- A boulder can be gone on one side only: tanks and legged units crush them on each side by themselves.
- "Failed to fetch community servers" in the console once somebody presses that setting: there are none to be had. Java says so without a network.
- **The whole client's memory** after three minutes of random hands: 420 MB, and no more after the fifth visit to the editor than after the third.
- **All that a campaign's owner can ask for**, right and wrong, while guests play and as servers follow each other: none failed but by being
  refused. Ten of the eleven intents also went through; `redirectExports` never did here, since no other base sent anything out ([sectors.md](sectors.md)
  has that against Java).
- **The ruins of a generated sector** can have a laser more on the clients. Their nodes are configured while the sector is made, which the clients are
  sent, and they do it once more in the finished world, where there is something to join (`Schematics.place`, `Net.setClientLoaded`).
- **An enemy's core** in `extractionOutpost` has 99,999 graphite on the server and 31,000 on a client: the map's world processors set it on each side.
- `rotation` of a sorter, an overflow gate and an underflow gate differs, and is up to 15: they keep in it to which side the next item goes.
- **Items in `origin`**, a load of five or six of sand more or fewer in a furnace or a vault on a client: drills aren't synced in Java, and those that drill
  in bursts hand over a whole load, by each side's own clock. The server's hash there is the same for 2,400 ticks whether buildings rest or not.
- **Each of the campaign's 46 sectors with a map**, a minute with a player in it: nothing differs but by what this file explains. The largest are `origin`
  (15,665 buildings that update; a tick took 43 ms with another process beside it), `planetaryTerminal` (9,270) and `stronghold` (8,304).
- The largest sectors take long to soak with `watch` and `plots`: seed 213 of a campaign with both didn't get through a minute in eight, and without
  `watch` it took two. That is the checking and no fault.

- **What looks for targets keep** (`Squares`, `BlockIndexer.kept`, `Units`, `EntityCollisions.pass`): 300,000 looks of turrets for buildings, 205,000 of them with an answer that was kept past a change of
  buildings, 4.9 million looks for units, 2.3 million moves, in eight games of 15 minutes, in each mode and with 1 to 4 ticks in an update. Not one was otherwise. With `Squares.moved` or
  `holds` broken, `fresh` says so within two minutes.
- **A unit that was in a building of a team that fell**, or of a hex that changed hands, can stand on the clients for good and isn't on the server. `Teams.destroyPayload` puts it out, which
  `unitSpawn` tells the clients, and kills it, which nobody tells them: `Teams.java` does the same. The soak met a fortress of that kind (seed 326, `hexPvp`), which led to fault 12.
- **The whole client in a fight** (`tools/play`, a computer's window and a phone's, a minute of the game each): 60 enemies, blocks and links that come and go every 5 ticks, light that goes on and off,
  the camera near and far. No warning, and the client's buildings were the server's in the end. Lasers that `view/Lasers` had kept were shown again 8,364 times, each time as many as the node had links to
  draw. Nodes aren't in `Groups.build`, since they don't update: a script finds them in `team:data().buildings`.
- **The client under random hands** (`hands.sh`, `survival` and `hexPvp`, two minutes each): nothing but the community servers that can't be fetched.
- **A round's world that is written once for everybody** (`Provider.together`): it is shared only without fog, one is made in each journey, and whoever was still loading gets their own.

## Decisions

- An accelerator that `owner.luau` puts down says that it can launch. It takes a million units of power and some minutes otherwise.
- Memory is measured after a collection, for all the sides together.
- What is still changing on the server during the last two seconds of a pause isn't compared. What differs counts only if it still
  does at a second look.
- A place that a client refuses is let pass only if a unit stood there (`validPlaceIgnoreUnits`), or if the client hasn't uncovered it yet. Any other is a problem.
