# Lane: watch

Somebody can watch a game without taking part in it. `docs/API.md`, "Watching", says what there is for whoever uses it. This is
for whoever goes on with it.

## How it works

Who watches has a connection as a player has, with `con.watching` (`src/api/Watchers.luau`), and a player entity that is **never
added** to the game (`con.player:add()` is never called). That one decision does most of the work: whatever counts, asks or
goes over `Groups.player` or a team's `players` hasn't got them, in upstream's code as in the modes'. What has to know of
them instead is what sends:

- `World.join` with `watches` makes the connection (`Watchers.add`) and lets `NetServer.connect` do the rest. `serve`'s assigner
  hands them to `Watchers.admit`: an entity id below zero, since the game's own ids go into its hash, and their view's team.
- `connectConfirm` goes to `Watchers.confirm`, not to `NetServer.connectConfirm`: no `PlayerJoin`, no message.
  `Connection.disconnect` calls `watching.left`, not `NetServer.onDisconnect`.
- `Intents.apply` has a list of its own for them (`watch`). What isn't on it is refused before anything reads it.
- What the server sends to all goes to every connection with `hasConnected`, theirs too. With fog, `Provider.watch` adds them to the
  players that `writeEntitySnapshotsTeam` writes for, and `writeWatched` writes for teams nobody plays in and for who sees everything
  (`Provider.unveiled`: the rule `fog` is off while something is written for them, their world and `setRules` too).
- The hook in upstream's `NetServer` is one field, `watchersOf(team)`: teammates' plans, `/t`, and that buildings are synced while
  nobody plays. It is nil while nobody watches.
- `Watchers.update`, after each step, says whom each follows (`choose`), whose view that is (`look`) and tells clients (`WatchNews`).

`con.player.team` is the view they have been sent. While there is fog it changes only with a new world (`show`), so it can lag
behind whom they follow, by `SHOWN`. `watching.home` is the last team that whom they followed played in: a player who is out of
a round is derelict, and with fog the watcher then sees nothing more, but mustn't get to another team that way.

### The place (`roblox/server/Game.luau`)

- A `Seat` has `watches`, what the place said (`watchesOf` checks it), and `at`, whom one with `canStep` went to. `apiWatches` makes the
  world's `watches` of both, whenever they join: at first, after `turn` and in each round.
- `cantWatch` is asked as they come, `follow` after every tick: who has nobody left to follow is let out (`dismiss`). It goes by the
  seats, so a player who loads the world again, or waits for the new round, is still there.
- `turn` makes a player a watcher and back: `worldDataBegin`, out of the world, and in again in the next tick, as a new round does it.
- They are `fresh` as they wait, so nobody's game stands still for them. While only they are there `idle` runs in place of
  `update`: `world:idle`, which sends snapshots of a paused game and steps nothing.
- The client's intent `play` is the server's own (`Game.take`), for who has `canPlay`. All else of theirs goes to the world as it is.

## Decided

- Whoever is out in Hex PvP stays a player on the derelict team, as before. They count as one.
- With fog they are sent every building and what each team has discovered, as every player is: upstream's client hides that itself.
  A changed client of a player's can see it too. Units, plans, team chat and pings are what the server keeps back.
- Whom a watcher was given is followed also after they lose. Another one is never chosen for them, unless they may step.
- They have no chat of their own: a word to the players is a part in the game, and commands go through chat.
- A place says a user id or a table with `watch`, the same in `mayEnter`, `server:watch` and the messages. What makes no sense lets nobody
  in: the place meant somebody who doesn't play, and they must not come in as a player for a typing error.
- One without `canStep` is let out when the player they watch leaves the world. The place's own word instead is `canStep`,
  `everything`, or `watch = true`.
- The admins' rights rest while they watch.

## Found on the way

- A world could play otherwise after another one: the flow fields' refresh went by the last world's time (`Host.reset`).
  `tests/api/WatchedGames.spec.luau` found it, with fog.

## Done

1. `lane/watch-01-server`: the world and the API.
2. `lane/watch-02-place`: the place: `mayEnter`'s answer, `server:watch`, `mostWatchers`, a still world, the messages.

The specs: `api/Watchers`, `api/WatchedGames` (whole games, with and without them), `net/WatchNews` and `roblox/Watching` (the place).
`tests/watching.luau` has what the first two share.

## Next

3. The client: the camera, the line at the bottom, the list of players, on a phone and with a gamepad.
